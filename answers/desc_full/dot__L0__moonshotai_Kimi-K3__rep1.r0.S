/* double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = x, rdx = y
 *   result returned in xmm0
 *
 * Uses AVX: 16 doubles per iteration in the main loop with four
 * independent ymm accumulators, then a 4-wide loop, then a scalar tail.
 */
    .text
    .globl  dot
    .type   dot, @function
dot:
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator 0
    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator 1
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator 2
    vxorpd  %ymm3, %ymm3, %ymm3     # accumulator 3
    xorl    %eax, %eax              # i = 0

    /* ---- main loop: 16 doubles per iteration ---- */
    movq    %rdi, %rcx
    subq    $15, %rcx               # iterate while i < n - 15
    cmpq    %rax, %rcx
    jle     .Lsmall

    .p2align 4
.Lloop16:
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi,%rax,8), %ymm5
    vmulpd  32(%rdx,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%rsi,%rax,8), %ymm6
    vmulpd  64(%rdx,%rax,8), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmovupd 96(%rsi,%rax,8), %ymm7
    vmulpd  96(%rdx,%rax,8), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $16, %rax
    cmpq    %rax, %rcx
    jg      .Lloop16

    /* merge the four partial accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

.Lsmall:
    /* ---- 4 doubles per iteration ---- */
    movq    %rdi, %rcx
    subq    $3, %rcx                # iterate while i < n - 3
    cmpq    %rax, %rcx
    jle     .Lreduce

    .p2align 4
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rax, %rcx
    jg      .Lloop4

.Lreduce:
    /* horizontal sum of ymm0 into xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # fold high 128 bits into low
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0     # fold high 64 bits into low

    /* ---- scalar tail: remaining 0..3 elements ---- */
    cmpq    %rdi, %rax
    jge     .Ldone

    .p2align 4
.Ltail:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %rdi, %rax
    jl      .Ltail

.Ldone:
    vzeroupper
    ret
    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
