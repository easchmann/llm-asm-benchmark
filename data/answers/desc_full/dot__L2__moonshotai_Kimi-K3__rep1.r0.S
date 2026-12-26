/* double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 calling convention:
 *   rdi = n, rsi = x, rdx = y
 *   result returned in xmm0
 *
 * Uses AVX (4 doubles per ymm register) with 4 independent
 * accumulators (16 elements per main-loop iteration).
 */
    .text
    .globl dot
    .type dot, @function
dot:
    vxorpd  %ymm0, %ymm0, %ymm0       # accumulator 0
    vxorpd  %ymm1, %ymm1, %ymm1       # accumulator 1
    vxorpd  %ymm2, %ymm2, %ymm2       # accumulator 2
    vxorpd  %ymm3, %ymm3, %ymm3       # accumulator 3

    xorl    %eax, %eax                # byte offset = 0
    movq    %rdi, %rcx
    shrq    $4, %rcx                  # number of full 16-element blocks
    je      .Ltail4

.Lloop16:
    vmovupd 0(%rsi,%rax), %ymm4
    vmulpd  0(%rdx,%rax), %ymm4, %ymm4
    vmovupd 32(%rsi,%rax), %ymm5
    vmulpd  32(%rdx,%rax), %ymm5, %ymm5
    vmovupd 64(%rsi,%rax), %ymm6
    vmulpd  64(%rdx,%rax), %ymm6, %ymm6
    vmovupd 96(%rsi,%rax), %ymm7
    vmulpd  96(%rdx,%rax), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $128, %rax
    decq    %rcx
    jne     .Lloop16

.Ltail4:
    movq    %rdi, %r8
    andq    $15, %r8                  # remaining elements (0..15)

.Lloop4:
    cmpq    $4, %r8
    jb      .Lreduce
    vmovupd 0(%rsi,%rax), %ymm4
    vmulpd  0(%rdx,%rax), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rax
    subq    $4, %r8
    jmp     .Lloop4

.Lreduce:                             # fold 4 ymm accumulators into xmm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ltail1:                              # final 0..3 scalar elements
    testq   %r8, %r8
    je      .Ldone
    vmovsd  0(%rsi,%rax), %xmm1
    vmulsd  0(%rdx,%rax), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    decq    %r8
    jmp     .Ltail1

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
