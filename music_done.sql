use amusic;
select * from spotify_data;
select * from track_data_final;



-- total row counts
select 
    (select count(*) from spotify_data) as total_spotify_rows,
    (select count(*) from track_data_final) as total_track_rows;

-- distinct value checks
select
    count(distinct track_id) as unique_tracks,
    count(distinct artist_name) as unique_artists,
    count(distinct album_id) as unique_albums
from track_data_final;

-- basic stats from spotify_data
select
    min(track_popularity),
    max(track_popularity),
    avg(track_popularity),
    min(artist_followers),
    max(artist_followers),
    avg(artist_followers),
    min(track_duration_min),
    max(track_duration_min),
    avg(track_duration_min)
from spotify_data;

-- basic stats from track_data_final
select
    min(track_popularity),
    max(track_popularity),
    avg(track_popularity),
    min(track_duration_ms),
    max(track_duration_ms),
    avg(track_duration_ms),
    min(artist_followers),
    max(artist_followers),
    avg(artist_followers)
from track_data_final;

-- null check: spotify_data
select
    sum(track_id is null),
    sum(track_name is null),
    sum(artist_name is null),
    sum(artist_genres is null),
    sum(artist_popularity is null),
    sum(artist_followers is null),
    sum(track_popularity is null)
from spotify_data;

-- null check: track_data_final
select
    sum(track_id is null),
    sum(track_name is null),
    sum(artist_name is null),
    sum(artist_popularity is null),
    sum(artist_followers is null),
    sum(artist_genres is null)
from track_data_final;

-- allow updates
set sql_safe_updates = 0;

-- fill missing genres
update spotify_data
set artist_genres = 'unknown'
where artist_genres is null;

update track_data_final
set artist_genres = 'unknown'
where artist_genres is null;

-- fill missing artist name
update track_data_final
set artist_name = 'unknown artist'
where artist_name is null;




-- delete invalid rows
delete from spotify_data where track_id is null;
delete from track_data_final where track_id is null;

-- fix artist name formatting
update track_data_final
set artist_name = lower(trim(artist_name));

-- kpi: popular artists
select 
    artist_name,
    round(avg(track_popularity), 2) as avg_popularity
from track_data_final
group by artist_name
order by avg_popularity desc
limit 10;

-- kpi: top follower artists
select
    artist_name,
    max(artist_followers) as followers
from track_data_final
group by artist_name
order by followers desc
limit 10;

-- kpi: yearly track count
select 
    year(album_release_date) as release_year,
    count(*)
from track_data_final
group by release_year
order by release_year;

-- kpi: longest tracks
select
    track_name,
    artist_name,
    track_duration_ms
from track_data_final
order by track_duration_ms desc
limit 10;

-- kpi: avg popularity by genre
select
    artist_genres,
    round(avg(track_popularity), 2)
from track_data_final
group by artist_genres
order by avg(track_popularity) desc;

-- master view (clean dataset for all analysis)
create or replace view master_view as
select
    t.track_id,
    t.track_name,
    lower(trim(t.artist_name)) as artist_name,
    cast(ifnull(t.artist_followers,0) as unsigned) as artist_followers,
    cast(ifnull(t.artist_popularity,0) as unsigned) as artist_popularity,
    case when t.artist_genres = '' or t.artist_genres is null 
         then 'unknown' else t.artist_genres end as artist_genres,
    t.track_popularity,
    t.track_duration_ms,
    s.track_duration_min,
    t.album_name,
    t.album_release_date,
    year(t.album_release_date) as release_year
from track_data_final t
join spotify_data s using(track_id);

-- stored procedure: filter by popularity
delimiter //
create procedure sp_popularity(in p_limit int)
begin
    select track_name, artist_name, track_popularity
    from master_view
    where track_popularity >= p_limit
    order by track_popularity desc;
end //
delimiter ;

-- follower ranking (highest = rank 1)
select
    artist_name,
    artist_followers,
    rank() over(order by cast(artist_followers as unsigned) desc) as follower_rank
from master_view
order by follower_rank;

-- popularity ranking
select
    track_name,
    track_popularity,
    dense_rank() over(order by track_popularity desc) as popularity_rank
from master_view
order by popularity_rank;

-- duration ranking
select
    track_name,
    artist_name,
    track_duration_ms,
    rank() over(order by track_duration_ms desc) as duration_rank
from master_view
order by duration_rank;


-- artist segmentation
 
select
    artist_name,
    artist_followers,

    case
        when artist_followers > 8000000 then 'tier 1 – mega star'
        when artist_followers > 3000000 then 'tier 2 – superstar'
        when artist_followers > 1000000 then 'tier 3 – rising artist'
        else 'tier 4 – emerging artist'
    end as segment

from master_view

order by
    case
        when artist_followers > 8000000 then 1
        when artist_followers > 3000000 then 2
        when artist_followers > 1000000 then 3
        else 4
    end,
    artist_followers desc;


-- audience segmentation
select
    track_name,
    artist_name,
    release_year,
    track_duration_ms,
    track_popularity,

    -- generation based on release year
    case
        when release_year >= 2020 then 'gen-z'
        when release_year between 2010 and 2019 then 'millennial'
        when release_year between 2000 and 2009 then 'gen-y'
        else 'classic generation'
    end as audience_generation,

    -- attention span based on track duration
    case
        when track_duration_ms < 180000 then 'short track'
        when track_duration_ms between 180000 and 300000 then 'medium track'
        else 'long track'
    end as duration_segment,

    -- trend level based on track popularity
    case
        when track_popularity >= 80 then 'viral hit'
        when track_popularity between 60 and 79 then 'mainstream popular'
        when track_popularity between 40 and 59 then 'moderately popular'
        else 'low popularity'
    end as popularity_segment,

    -- final audience segmentation (combined model)
    case
        when release_year >= 2020 
             and track_popularity >= 80 
             and track_duration_ms < 180000
            then 'gen-z viral short-song audience'

        when release_year >= 2020 
             and track_popularity >= 60 
             and track_duration_ms between 180000 and 300000
            then 'gen-z mainstream audience'

        when release_year between 2010 and 2019 
             and track_duration_ms between 180000 and 300000
            then 'millennial balanced listeners'

        when release_year between 2010 and 2019 
             and track_duration_ms > 300000
            then 'millennial long-form listeners'

        when release_year between 2000 and 2009 
             and track_popularity between 60 and 79
            then 'gen-y mainstream audience'

        when release_year < 2000 
             and track_duration_ms > 300000
            then 'classic deep listeners'

        else 'mixed general audience'
    end as final_audience_segment

from master_view
order by release_year desc, track_popularity desc;
