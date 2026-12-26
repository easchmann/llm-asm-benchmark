/* atax: y = A^T (A x)
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 */
    .text
    .globl  atax
    .type   atax, @function
atax:
    pushq   %rbp
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-16, %rbx          /* rbx = n rounded down to a multiple of 16 */
    movq    %rsi, %rbp
    andq    $-4,  %rbp          /* rbp = n rounded down to a multiple of 4  */

    /* ---------------- Phase 1: tmp[i] = dot(A[i,:], x) ---------------- */
    xorl    %r10d, %r10d        /* i = 0 */
    movq    %rdx, %r11          /* r11 = pointer to current row of A */
.Lp1_i:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorl    %eax, %eax          /* j = 0 */
    cmpq    %rbx, %rax
    jae     .Lp1_4check
.Lp1_16:                        /* 16 doubles per iteration */
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  (%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%r11,%rax,8), %ymm5
    vmulpd  32(%rcx,%rax,8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd 64(%r11,%rax,8), %ymm6
    vmulpd  64(%rcx,%rax,8), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    vmovupd 96(%r11,%rax,8), %ymm7
    vmulpd  96(%rcx,%rax,8), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $16, %rax
    cmpq    %rbx, %rax
    jb      .Lp1_16
.Lp1_4check:
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    cmpq    %rbp, %rax
    jae     .Lp1_hsum
.Lp1_4:                         /* 4 doubles per iteration */
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  (%rcx,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %rbp, %rax
    jb      .Lp1_4
.Lp1_hsum:                      /* horizontal sum of ymm0 into xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    cmpq    %rsi, %rax
    jae     .Lp1_store
.Lp1_scalar:                    /* leftover elements */
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lp1_scalar
.Lp1_store:
    vmovsd  %xmm0, (%r9,%r10,8) /* tmp[i] = result */
    leaq    (%r11,%rsi,8), %r11 /* next row of A */
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lp1_i

    /* ---------------- Phase 2: y = A^T tmp ---------------- */
    /* y[0..n-1] = 0 */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax
    cmpq    %rbp, %rax
    jae     .Lzero_scalar_check
.Lzero4:
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %rbp, %rax
    jb      .Lzero4
.Lzero_scalar_check:
    cmpq    %rsi, %rax
    jae     .Laxpy_init
.Lzero_scalar:
    vmovsd  %xmm0, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lzero_scalar

.Laxpy_init:
    /* for each i: y += tmp[i] * A[i,:] */
    xorl    %r10d, %r10d        /* i = 0 */
    movq    %rdx, %r11          /* r11 = pointer to current row of A */
.Lp2_i:
    vbroadcastsd (%r9,%r10,8), %ymm1
    xorl    %eax, %eax          /* j = 0 */
    cmpq    %rbx, %rax
    jae     .Lp2_4check
.Lp2_16:                        /* 16 doubles per iteration */
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  (%r8,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rax,8)
    vmovupd 32(%r11,%rax,8), %ymm5
    vmulpd  %ymm1, %ymm5, %ymm5
    vaddpd  32(%r8,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, 32(%r8,%rax,8)
    vmovupd 64(%r11,%rax,8), %ymm6
    vmulpd  %ymm1, %ymm6, %ymm6
    vaddpd  64(%r8,%rax,8), %ymm6, %ymm6
    vmovupd %ymm6, 64(%r8,%rax,8)
    vmovupd 96(%r11,%rax,8), %ymm7
    vmulpd  %ymm1, %ymm7, %ymm7
    vaddpd  96(%r8,%rax,8), %ymm7, %ymm7
    vmovupd %ymm7, 96(%r8,%rax,8)
    addq    $16, %rax
    cmpq    %rbx, %rax
    jb      .Lp2_16
.Lp2_4check:
    cmpq    %rbp, %rax
    jae     .Lp2_scalar_check
.Lp2_4:                         /* 4 doubles per iteration */
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vaddpd  (%r8,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r8,%rax,8)
    addq    $4, %rax
    cmpq    %rbp, %rax
    jb      .Lp2_4
.Lp2_scalar_check:
    cmpq    %rsi, %rax
    jae     .Lp2_next
.Lp2_scalar:                    /* leftover elements */
    vmovsd  (%r11,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vaddsd  (%r8,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lp2_scalar
.Lp2_next:
    leaq    (%r11,%rsi,8), %r11 /* next row of A */
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lp2_i

    vzeroupper
    popq    %rbx
    popq    %rbp
    ret
    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
