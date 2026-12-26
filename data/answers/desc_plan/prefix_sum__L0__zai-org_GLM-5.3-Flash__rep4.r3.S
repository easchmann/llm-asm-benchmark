/* prefix_sum(long n, const long *a, long *out)                */
/* System V AMD64: n = rdi, a = rsi, out = rdx                 */
/* Computes out[i] = a[0] + ... + a[i] for i in [0, n).        */
/* AVX2 main loop: 4 elements per iteration (2-step in-block   */
/* scan), scalar carry across blocks; scalar loop for the      */
/* n mod 4 tail.  AT&T syntax.                                 */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    /* rcx = element counter i (number of elements already done) */
    xorl    %ecx, %ecx
    /* r8 = scalar running carry s = 0 */
    xorl    %r8d, %r8d
    /* ymm4 = zero vector (blend source) */
    vpxor   %xmm4, %xmm4, %xmm4
    /* r11 = limit = n rounded down to a multiple of 4 */
    movq    %rdi, %r11
    andq    $-4, %r11
    /* if limit == 0 (n = 1..3), skip the vector loop entirely */
    testq   %r11, %r11
    jz      .Lscalar_tail

.Lvec_loop:
    /* ymm3 = [d0, d1, d2, d3] = a[i..i+3] (qword 0 = d0) */
    vmovdqu (%rsi), %ymm3

    /* ---- step 1 of the in-block scan ---- */
    /* ymm1 = [d0, d0, d2, d2] */
    vpermq  $0xA0, %ymm3, %ymm1
    /* ymm1 = [0, d0, 0, d2]: blend selects src2 (ymm1) on 32-bit
       lanes 2,3,6,7 (mask 0xCC) and src1 (zero) elsewhere */
    vpblendd $0xCC, %ymm1, %ymm4, %ymm1
    /* ymm0 = t = [d0, d0+d1, d2, d2+d3] */
    vpaddq  %ymm3, %ymm1, %ymm0

    /* ---- step 2 of the in-block scan ---- */
    /* ymm2 = all qwords = t1 (t1 = d0+d1) */
    vpermq  $0x55, %ymm0, %ymm2
    /* ymm2 = [0, 0, t1, t1]: keep t1 on 32-bit lanes 4..7 (mask 0xF0),
       zero lanes 0..3 */
    vpblendd $0xF0, %ymm2, %ymm4, %ymm2
    /* ymm0 = full inclusive scan [d0, d0+d1, d0+d1+d2, d0+d1+d2+d3] */
    vpaddq  %ymm2, %ymm0, %ymm0

    /* add the running carry s to every lane */
    vmovq   %r8, %xmm5
    vpbroadcastq %xmm5, %ymm5
    vpaddq  %ymm5, %ymm0, %ymm0

    /* store the 4 prefix sums (unaligned; no alignment assumption) */
    vmovdqu %ymm0, (%rdx)

    /* new carry = total of this block = lane 3 of ymm0 */
    vextracti128 $1, %ymm0, %xmm6
    vpextrq $1, %xmm6, %r8

    /* advance pointers and counter; loop while i < limit */
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $4, %rcx
    cmpq    %r11, %rcx
    jb      .Lvec_loop

.Lscalar_tail:
    /* handle the last (n mod 4) elements (or all of them when n < 4) */
    cmpq    %rdi, %rcx
    jae     .Ldone
    movq    (%rsi), %rax
    addq    %rax, %r8
    movq    %r8, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $1, %rcx
    jmp     .Lscalar_tail

.Ldone:
    vzeroupper
    ret
    .size   prefix_sum, .-prefix_sum
