/* TEST: expected_exit=3 */
main(){auto i,s; i=0; s=0; while(i<10){if(i==3) break; s=s+i; i++;} return(s);}
