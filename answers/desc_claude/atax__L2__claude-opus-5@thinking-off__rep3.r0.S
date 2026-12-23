    .text
    .globl atax
    .type atax, @function

/* void atax(long m, long n, const double *A, const double *x,
             double *y, double *tmp)
   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp        */

atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    /* r10 = row stride in bytes = n*8 */
    movq    %rsi, %r10
    shlq    $3, %r10

/* ---------------- Phase 1:  tmp = A * x ---------------- */

    movq    %rdx, %r11          /* r11 = row pointer -> A + i*n */
    xorq    %rbx, %rbx          /* rbx = i */

.Lp1_row:
    /* dot product of row r11 (length n) with x (rcx) */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    xorq    %rax, %rax          /* j = 0 */

    movq    %rsi, %r12
    andq    $-16, %r12          /* j limit for 16-wide blocks */
    jz      .Lp1_blk4_setup

.Lp1_blk16:
    vmovupd (%r11,%rax,8), %ymm4
    vmovupd 32(%r11,%rax,8), %ymm5
    vmovupd 64(%r11,%rax,8), %ymm6
    vmovupd 96(%r11,%rax,8), %ymm7
    vmulpd  (%rcx,%rax,8), %ymm4, %ymm4
    vmulpd  32(%rcx,%rax,8), %ymm5, %ymm5
    vmulpd  64(%rcx,%rax,8), %ymm6, %ymm6
    vmulpd  96(%rcx,%rax,8), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $16, %rax
    cmpq    %r12, %rax
    jb      .Lp1_blk16

.Lp1_blk4_setup:
    /* combine the four accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    movq    %rsi, %r12
    andq    $-4, %r12
    cmpq    %r12, %rax
    jae     .Lp1_reduce

.Lp1_blk4:
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  (%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %r12, %rax
    jb      .Lp1_blk4

.Lp1_reduce:
    /* horizontal sum of ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* scalar tail */
    cmpq    %rsi, %rax
    jae     .Lp1_store

.Lp1_tail:
    vmovsd  (%r11,%rax,8), %xmm4
    vmulsd  (%rcx,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %rsi, %rax
    jb      .Lp1_tail

.Lp1_store:
    vmovsd  %xmm0, (%r9,%rbx,8)

    addq    %r10, %r11
    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jb      .Lp1_row

/* ---------------- Phase 2:  y = A^T * tmp ---------------- */

    /* zero y[0..n-1] */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    movq    %rsi, %r12
    andq    $-4, %r12
    cmpq    %r12, %rax
    jae     .Lp2_zt

.Lp2_zv:
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r12, %rax
    jb      .Lp2_zv

.Lp2_zt:
    cmpq    %rsi, %rax
    jae     .Lp2_setup

.Lp2_zs:
    vmovsd  %xmm0, (%r8,%rax,8)
    addq    $1, %rax
    cmpq    %rsi, %rax
    jb      .Lp2_zs

.Lp2_setup:
    movq    %rdx, %r11          /* row pointer */
    xorq    %rbx, %rbx          /* i */

    movq    %rsi, %r13
    andq    $-16, %r13          /* 16-wide limit */
    movq    %rsi, %r14
    andq    $-4, %r14           /* 4-wide limit */

.Lp2_row:
    vbroadcastsd (%r9,%rbx,8), %ymm15   /* s = tmp[i] */

    xorq    %rax, %rax
    testq   %r13, %r13
    jz      .Lp2_blk4_chk

.Lp2_blk16:
    vmovupd (%r11,%rax,8), %ymm4
    vmovupd 32(%r11,%rax,8), %ymm5
    vmovupd 64(%r11,%rax,8), %ymm6
    vmovupd 96(%r11,%rax,8), %ymm7
    vmulpd  %ymm15, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm6, %ymm6
    vmulpd  %ymm15, %ymm7, %ymm7
    vaddpd  (%r8,%rax,8), %ymm4, %ymm4
    vaddpd  32(%r8,%rax,8), %ymm5, %ymm5
    vaddpd  64(%r8,%rax,8), %ymm6, %ymm6
    vaddpd  96(%r8,%rax,8), %ymm7, %ymm7
    vmovupd %ymm4, (%r8,%rax,8)
    vmovupd %ymm5, 32(%r8,%rax,8)
    vmovupd %ymm6, 64(%r8,%rax,8)
    vmovupd %ymm7, 96(%r8,%rax,8)
    addq    $16, %rax
    cmpq    %r13, %rax
    jb      .Lp2_blk16

.Lp2_blk4_chk:
    cmpq    %r14, %rax
    jae     .Lp2_tail_chk

.Lp2_blk4:
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  (%r8,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %r14, %rax
    jb      .Lp2_blk4

.Lp2_tail_chk:
    cmpq    %rsi, %rax
    jae     .Lp2_next

.Lp2_tail:
    vmovsd  (%r11,%rax,8), %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  (%r8,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rax,8)
    addq    $1, %rax
    cmpq    %rsi, %rax
    jb      .Lp2_tail

.Lp2_next:
    addq    %r10, %r11
    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jb      .Lp2_row

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
