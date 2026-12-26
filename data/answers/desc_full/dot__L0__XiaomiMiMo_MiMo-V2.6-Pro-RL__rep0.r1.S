    .text
    .p2align 4
    .globl  dot
    .type   dot, @function
dot:
    /* System V AMD64:  rdi = n, rsi = x, rdx = y,  result returned in xmm0 */

    movq    %rdi, %rcx
    shrq    $4, %rcx                 /* number of full 16-element blocks    */
    movq    %rdi, %r8
    andq    $15, %r8                 /* leftover element count (0..15)      */

    /* Four independent 256-bit accumulators: hides the add latency and
       keeps the products of different blocks separate.                    */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    /* Scalar accumulator for the last few elements.  It must *not* be one
       of the vector accumulators: a 128-bit VEX op zeroes the upper half of
       the destination YMM register, which would discard saved lanes.      */
    vxorpd  %ymm8, %ymm8, %ymm8

    testq   %rcx, %rcx
    je      .Ltail

    .p2align 4
.Lloop16:
    vmovupd  0(%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7
    vmulpd   0(%rdx), %ymm4, %ymm4
    vmulpd  32(%rdx), %ymm5, %ymm5
    vmulpd  64(%rdx), %ymm6, %ymm6
    vmulpd  96(%rdx), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $128, %rsi
    addq    $128, %rdx
    decq    %rcx
    jne     .Lloop16

.Ltail:
    cmpq    $4, %r8
    jl      .Lrest

.Lloop4:                             /* leftovers in chunks of 4 doubles   */
    vmovupd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0      /* 256-bit add: all lanes preserved   */
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %r8
    cmpq    $4, %r8
    jge     .Lloop4

.Lrest:                              /* remaining 0..3 elements, scalar    */
    testq   %r8, %r8
    je      .Lsum
.Lstr:
    vmovsd  (%rsi), %xmm4
    vmulsd  (%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm8, %xmm8
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jne     .Lstr

.Lsum:                               /* horizontal reduction of 8 lanes    */
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm3, %ymm2, %ymm2
    vaddpd      %ymm2, %ymm0, %ymm0       /* ymm0 = 8 partial sums         */
    vhaddpd     %ymm0, %ymm0, %ymm0       /* 8 -> 4 partial sums           */
    vextractf128 $1, %ymm0, %xmm4
    vaddpd      %xmm4, %xmm0, %xmm0       /* 4 -> 2 partial sums           */
    vhaddpd     %xmm0, %xmm0, %xmm0       /* 2 -> one sum in the low word  */
    vaddsd      %xmm8, %xmm0, %xmm0       /* add the scalar tail           */
    vzeroupper
    ret

    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
