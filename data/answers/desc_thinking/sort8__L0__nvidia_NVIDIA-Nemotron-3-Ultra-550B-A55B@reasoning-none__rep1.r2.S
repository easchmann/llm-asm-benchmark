.globl sort8
.type   sort8, @function
.align 16
sort8:
    /* rdi = n (64-bit), rsi = a (pointer) */
    mov     %rdi, %rax
    shr     $3, %rax                 # rax = n/8  (number of groups)
    test    %rax, %rax
    jle     .Lend

.Lgroup_loop:
    /* Load 8 elements from a into two YMM registers */
    vmovdqu (%rsi), %ymm0            # v[0..3]
    vmovdqu 32(%rsi), %ymm1          # v[4..7]

    /* Comparator 0: {0,1}  lanes 0 and 1 in ymm0 */
    vmovdqa %ymm0, %ymm2
    vpermq  $0b00011011, %ymm0, %ymm2 # swap 0<->1, 2<->3
    vmaxpd  %ymm2, %ymm0, %ymm3
    vminpd  %ymm2, %ymm0, %ymm0       # ymm0 now sorted pairs (0,1) (2,3)

    /* Comparator 1: {2,3} already handled by same permute */

    /* Comparator 2: {4,5}  lanes 0 and 1 in ymm1 */
    vmovdqa %ymm1, %ymm2
    vpermq  $0b00011011, %ymm1, %ymm2
    vmaxpd  %ymm2, %ymm1, %ymm3
    vminpd  %ymm2, %ymm1, %ymm1       # ymm1 sorted pairs (4,5) (6,7)

    /* Comparator 3: {6,7} already handled */

    /* Comparator 4: {0,2}  lanes 0 and 2 in ymm0 */
    vpermq  $0b10001000, %ymm0, %ymm2 # swap 0<->2, 1<->3
    vmaxpd  %ymm2, %ymm0, %ymm3
    vminpd  %ymm2, %ymm0, %ymm0

    /* Comparator 5: {1,3}  lanes 1 and 3 in ymm0 (already swapped by same permute) */

    /* Comparator 6: {4,6}  lanes 0 and 2 in ymm1 */
    vpermq  $0b10001000, %ymm1, %ymm2
    vmaxpd  %ymm2, %ymm1, %ymm3
    vminpd  %ymm2, %ymm1, %ymm1

    /* Comparator 7: {5,7}  lanes 1 and 3 in ymm1 */

    /* Comparator 8: {1,2}  cross ymm0 lanes 1 and 2 */
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm2 # ymm2 = [lane2,3, lane0,1] of ymm0
    vblendpd   $0b0110, %ymm2, %ymm0, %ymm3 # pick lane1 from ymm0, lane2 from ymm2
    vmaxpd     %ymm0, %ymm3, %ymm4
    vminpd     %ymm0, %ymm3, %ymm5
    /* write back lane1 and lane2 */
    vblendpd   $0b1101, %ymm0, %ymm4, %ymm0 # keep lane0,3 from ymm0, lane1 from ymm4
    vblendpd   $0b1101, %ymm2, %ymm5, %ymm2
    vperm2f128 $0x01, %ymm2, %ymm0, %ymm0   # restore order

    /* Comparator 9: {5,6}  cross ymm1 lanes 1 and 2 */
    vperm2f128 $0x01, %ymm1, %ymm1, %ymm2
    vblendpd   $0b0110, %ymm2, %ymm1, %ymm3
    vmaxpd     %ymm1, %ymm3, %ymm4
    vminpd     %ymm1, %ymm3, %ymm5
    vblendpd   $0b1101, %ymm1, %ymm4, %ymm1
    vblendpd   $0b1101, %ymm2, %ymm5, %ymm2
    vperm2f128 $0x01, %ymm2, %ymm1, %ymm1

    /* Comparator 10: {0,4}  ymm0 lane0 vs ymm1 lane0 */
    vmovdqa   %ymm0, %ymm2
    vperm2f128 $0x20, %ymm2, %ymm1, %ymm2   # ymm2 = [ymm1 lo, ymm0 lo]
    vmaxpd    %ymm2, %ymm0, %ymm3
    vminpd    %ymm2, %ymm0, %ymm0           # ymm0 lane0 = min(v0,v4)
    vperm2f128 $0x31, %ymm3, %ymm1, %ymm1   # ymm1 lane0 = max(v0,v4)

    /* Comparator 11: {3,7}  ymm0 lane3 vs ymm1 lane3 */
    vperm2f128 $0x31, %ymm0, %ymm1, %ymm2   # ymm2 = [ymm0 hi, ymm1 hi]
    vmaxpd     %ymm2, %ymm0, %ymm3
    vminpd     %ymm2, %ymm0, %ymm0
    vperm2f128 $0x20, %ymm1, %ymm3, %ymm1

    /* Comparator 12: {1,5}  ymm0 lane1 vs ymm1 lane1 */
    vperm2f128 $0x20, %ymm0, %ymm1, %ymm2   # lanes 1
    vpermq     $0b01010101, %ymm2, %ymm2    # broadcast lane1
    vmaxpd     %ymm2, %ymm0, %ymm3
    vminpd     %ymm2, %ymm0, %ymm0
    vperm2f128 $0x31, %ymm1, %ymm3, %ymm1

    /* Comparator 13: {2,6}  ymm0 lane2 vs ymm1 lane2 */
    vperm2f128 $0x31, %ymm0, %ymm1, %ymm2
    vpermq     $0b10101010, %ymm2, %ymm2    # broadcast lane2
    vmaxpd     %ymm2, %ymm0, %ymm3
    vminpd     %ymm2, %ymm0, %ymm0
    vperm2f128 $0x20, %ymm3, %ymm1, %ymm1

    /* Comparator 14: {1,4}  ymm0 lane1 vs ymm1 lane0 */
    vperm2f128 $0x20, %ymm0, %ymm1, %ymm2   # [ymm1.lo, ymm0.lo]
    vpermq     $0b01000100, %ymm2, %ymm2    # lane1 of ymm0, lane0 of ymm1
    vmaxpd     %ymm2, %ymm0, %ymm3
    vminpd     %ymm2, %ymm0, %ymm4
    /* write back lane1 of ymm0 from ymm3, lane0 of ymm1 from ymm4 */
    vblendpd   $0b1101, %ymm0, %ymm3, %ymm0
    vblendpd   $0b1110, %ymm1, %ymm4, %ymm1

    /* Comparator 15: {3,6}  ymm0 lane3 vs ymm1 lane2 */
    vperm2f128 $0x31, %ymm0, %ymm1, %ymm2   # [ymm0.hi, ymm1.hi]
    vpermq     $0b11101110, %ymm2, %ymm2    # lane3 of ymm0, lane2 of ymm1
    vmaxpd     %ymm2, %ymm0, %ymm3
    vminpd     %ymm2, %ymm0, %ymm4
    vblendpd   $0b0111, %ymm0, %ymm3, %ymm0
    vblendpd   $0b1011, %ymm1, %ymm4, %ymm1

    /* Comparator 16: {2,4}  ymm0 lane2 vs ymm1 lane0 */
    vperm2f128 $0x20, %ymm0, %ymm1, %ymm2
    vpermq     $0b10001000, %ymm2, %ymm2
    vmaxpd     %ymm2, %ymm0, %ymm3
    vminpd     %ymm2, %ymm0, %ymm4
    vblendpd   $0b1011, %ymm0, %ymm3, %ymm0
    vblendpd   $0b1110, %ymm1, %ymm4, %ymm1

    /* Comparator 17: {3,5}  ymm0 lane3 vs ymm1 lane1 */
    vperm2f128 $0x31, %ymm0, %ymm1, %ymm2
    vpermq     $0b01100110, %ymm2, %ymm2
    vmaxpd     %ymm2, %ymm0, %ymm3
    vminpd     %ymm2, %ymm0, %ymm4
    vblendpd   $0b0111, %ymm0, %ymm3, %ymm0
    vblendpd   $0b1101, %ymm1, %ymm4, %ymm1

    /* Comparator 18: {3,4}  ymm0 lane3 vs ymm1 lane0 */
    vperm2f128 $0x30, %ymm0, %ymm1, %ymm2   # [ymm0.hi, ymm1.lo]
    vpermq     $0b00110011, %ymm2, %ymm2    # lane3 of ymm0, lane0 of ymm1
    vmaxpd     %ymm2, %ymm0, %ymm3
    vminpd     %ymm2, %ymm0, %ymm4
    vblendpd   $0b0111, %ymm0, %ymm3, %ymm0
    vblendpd   $0b1110, %ymm1, %ymm4, %ymm1

    /* Store back */
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    add     $64, %rsi
    dec     %rax
    jnz     .Lgroup_loop

.Lend:
    vzeroupper
    ret
.size sort8, .-sort8
