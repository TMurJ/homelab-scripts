#!/usr/bin/env bash
 #weather_params="Elberta+Alabama?u?format=%l+%t+(%f)+%c+%C+%w+%h"
 #weather_params="Elberta+Alabama?u&format=%l+%t+(%f/Humidity:%h)\n+%c+%C+%w+Moon:%m%M+%p"
 weather_params="Elberta+Alabama?u&format=%l+%t+(%f/Humidity:%h)"
 weather_params2="Elberta+Alabama?u&format=%c+%C+%w+Moon:%m%M+%p"
#%T = current time
 data_path="$HOME/.config/fastfetch/data-weather.txt"
 data_path2="$HOME/.config/fastfetch/data-weather_l2.txt"
 #duration=3600
 duration=60
 conn_time=5
 max_time=8

 getWeather() {
     if [[ -e "$data_path" ]]; then
         weather_date="$(stat -c '%Y' "$data_path")"
         current_date="$(date +%s)"
         date_diff=$(($current_date - $weather_date))
	 #echo Date_Diff: ${date_diff}

         if [ "$date_diff" -ge $duration ]; then
             getWeatherData
             setWeatherData
         else
             setWeatherData
         fi
     else
         getWeatherData
         setWeatherData
     fi

     showWeatherData
 }
 getWeatherData() {
     #curl -s --connect-timeout $conn_time -m $max_time "https://wttr.in/$weather_params" > "$data_path" || quit 'service unreachable'
     #curl -s --connect-timeout $conn_time -m $max_time "http://wttr.in/$weather_params" > "$data_path" || quit 'service unreachable'
     #echo "http://wttr.in/$weather_params"
     #curl -s "http://wttr.in/$weather_params" > "$data_path" || quit 'service unreachable'
     curl -s "http://wttr.in/$weather_params2" > "$data_path2" || quit 'service unreachable'
 }
 setWeatherData() {
     weather_data="$(cat "$data_path2")"
 }
 showWeatherData() {
     echo "$weather_data"
 }
 quit() {
     if [[ "$1" = 0 ]]
     then
             exit 0
     else
             echo "$1" > "$data_path2"
             printf "%b\n" "$1"
             exit 1
     fi
 }
 getWeather
 quit 0

: <<'END_COMMENT'
Formatting Codes
    c    Weather condition,
    C    Weather condition textual name,
    x    Weather condition, plain-text symbol,
    h    Humidity,
    t    Temperature (Actual),
    f    Temperature (Feels Like),
    w    Wind,
    l    Location,
    m    Moon phase 🌑🌒🌓🌔🌕🌖🌗🌘,
    M    Moon day,
    p    Precipitation (mm/3 hours),
    P    Pressure (hPa),
    u    UV index (1-12),

    D    Dawn*,
    S    Sunrise*,
    z    Zenith*,
    s    Sunset*,
    d    Dusk*,
    T    Current time*,
    Z    Local timezone.

(*times are shown in the local timezone)
END_COMMENT
