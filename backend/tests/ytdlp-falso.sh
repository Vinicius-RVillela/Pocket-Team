#!/bin/sh
# Imita o `yt-dlp`: escreve uma legenda na pasta atual e o título na saída.
printf 'WEBVTT\n\n00:01.000 --> 00:02.000\nbom dia a todos\n' >v.pt.vtt
echo 'Video de teste'
