/* TEST: expected_exit=67 */
main(){auto p; p="ABC"; return((p[0] >> 16) & 255);}
