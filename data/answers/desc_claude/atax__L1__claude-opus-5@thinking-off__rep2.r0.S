    .text
    .globl atax
    .type atax, @function

/* void atax(long m, long n, const double *A, const double *x,
             double *y, double *tmp)
   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp         */

atax:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* m <= 0 or n <= 0 -> nothing to do (callers guarantee >= 1) */
    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    movq    %rdi, %r12          /* m */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A (running row pointer) */
    movq    %rcx, %r15          /* x */
    movq    %r8,  %rbx          /* y */
    movq    %r9,  %rbp          /* tmp */

    /* ---------------- y[0..n-1] = 0 ---------------- */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
    movq    %r13, %rcx
    subq    $4, %rcx            /* rcx = n-4; loop while rax <= n-4 */
    jb      .Lzero_tail
.Lzero_loop:
    vmovupd %ymm0, (%rbx,%rax,8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jbe     .Lzero_loop
.Lzero_tail:
    cmpq    %r13, %rax
    jae     .Lzero_end
.Lzero_tail_loop:
    movq    $0, (%rbx,%rax,8)
    incq    %rax
    cmpq    %r13, %rax
    jb      .Lzero_tail_loop
.Lzero_end:

    /* n_vec = n & ~3  : number of elements handled by the 4-wide body */
    movq    %r13, %r10
    andq    $-4, %r10           /* r10 = n_vec */

    xorq    %r11, %r11          /* i = 0 */

/* ================= row loop ================= */
.Lrow:
    /* ---- pass 1: s = sum_j A[i][j] * x[j] ---- */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rax, %rax

    /* 8-wide unrolled part */
    movq    %r13, %rcx
    andq    $-8, %rcx           /* n & ~7 */
    je      .Ldot4
.Ldot8:
    vmovupd (%r14,%rax,8),   %ymm3
    vmovupd 32(%r14,%rax,8), %ymm4
    vmulpd  (%r15,%rax,8),   %ymm3, %ymm3
    vmulpd  32(%r15,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $8, %rax
    cmpq    %rcx, %rax
    jb      .Ldot8

.Ldot4:
    vaddpd  %ymm2, %ymm1, %ymm1
    cmpq    %r10, %rax
    jae     .Ldot_reduce
.Ldot4_loop:
    vmovupd (%r14,%rax,8), %ymm3
    vmulpd  (%r15,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Ldot4_loop

.Ldot_reduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1      /* xmm1[0] = vector partial sum */

    /* scalar remainder of the dot product */
    cmpq    %r13, %rax
    jae     .Ldot_store
.Ldot_scalar:
    vmovsd  (%r14,%rax,8), %xmm3
    vmulsd  (%r15,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    incq    %rax
    cmpq    %r13, %rax
    jb      .Ldot_scalar

.Ldot_store:
    vmovsd  %xmm1, (%rbp,%r11,8)     /* tmp[i] = s */
    vbroadcastsd %xmm1, %ymm0        /* ymm0 = {s,s,s,s} */

    /* ---- pass 2: y[j] += A[i][j] * s ---- */
    xorq    %rax, %rax
    movq    %r13, %rcx
    andq    $-8, %rcx
    je      .Lax4
.Lax8:
    vmovupd (%r14,%rax,8),   %ymm3
    vmovupd 32(%r14,%rax,8), %ymm4
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4
    vaddpd  (%rbx,%rax,8),   %ymm3, %ymm3
    vaddpd  32(%rbx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm3, (%rbx,%rax,8)
    vmovupd %ymm4, 32(%rbx,%rax,8)
    addq    $8, %rax
    cmpq    %rcx, %rax
    jb      .Lax8

.Lax4:
    cmpq    %r10, %rax
    jae     .Lax_scalar_chk
.Lax4_loop:
    vmovupd (%r14,%rax,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd  (%rbx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rbx,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lax4_loop

.Lax_scalar_chk:
    cmpq    %r13, %rax
    jae     .Lrow_next
.Lax_scalar:
    vmovsd  (%r14,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%rbx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rbx,%rax,8)
    incq    %rax
    cmpq    %r13, %rax
    jb      .Lax_scalar

.Lrow_next:
    leaq    (%r14,%r13,8), %r14      /* A += n  (next row) */
    incq    %r11
    cmpq    %r12, %r11
    jb      .Lrow

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
