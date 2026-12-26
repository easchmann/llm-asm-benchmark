/*
 * mm3.S — void mm3(long ni, long nj, long nk, long nl, long nm,
 *                  double *E, const double *A, const double *B,
 *                  double *F, const double *C, const double *D, double *G)
 *
 * Computes G = (A*B)*(C*D) as E = A*B, F = C*D, then G = E*F.
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI. AVX (no AVX-512).
 *
 * Changes vs. the previous attempt (which failed the tests):
 *   - The macro-based version was replaced by three directly written loop
 *     nests with explicit unique local (.L*) labels, so no expansion or
 *     duplicated-numeric-label subtleties can affect code generation.
 *   - The size/pointer spill area is a plain "sub $64, %rsp" frame with
 *     movq stores, re-derived from scratch:
 *       after 6 callee-saved pushes (48 bytes) + 64 bytes alloc,
 *       entry_rsp = rsp + 112; stack args A,B,F,C,D,G sit at
 *       entry_rsp+8 .. entry_rsp+48  ->  rsp+120 .. rsp+160.
 *     Saved values: ni=0(%rsp), nj=8, nk=16, nl=24, nm=32, E=40.
 */

    .text
    .p2align 4
    .globl mm3
    .type  mm3, @function

/*
 * Shared kernel register roles (identical for all three products):
 *   rdi = p (rows of X), rsi = q (cols of X/Z), rdx = r (inner dim)
 *   rcx = X base, r8 = Y base, r9 = Z base
 *   rbx = i, rbp = k, rax = j
 *   r13 = row i of X (advances 8*q), r14 = row i of Y (advances 8*r)
 *   r15 = row k of Z (reset to Z for each i, advances 8*q)
 *   r10 = q & -4 (vector reach), r11 = 8*q
 *   ymm0 = broadcast of Y[i][k], ymm1/ymm2 = temporaries
 */

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp               /* entry_rsp = rsp + 112 */

    movq    %rdi, 0(%rsp)           /* ni */
    movq    %rsi, 8(%rsp)           /* nj */
    movq    %rdx, 16(%rsp)          /* nk */
    movq    %rcx, 24(%rsp)          /* nl */
    movq    %r8,  32(%rsp)          /* nm */
    movq    %r9,  40(%rsp)          /* E  */
    /* stack args: A=120(%rsp) B=128 F=136 C=144 D=152 G=160 */

/* ================= E (ni x nj) = A (ni x nk) x B (nk x nj) ================= */
    movq    16(%rsp), %rdx          /* r = nk */
    movq    0(%rsp),  %rdi          /* p = ni */
    movq    8(%rsp),  %rsi          /* q = nj */
    movq    40(%rsp), %rcx          /* X = E */
    movq    120(%rsp), %r8          /* Y = A */
    movq    128(%rsp), %r9          /* Z = B */

    movq    %rsi, %r10
    andq    $-4, %r10               /* r10 = q & -4 */
    movq    %rsi, %r11
    shlq    $3, %r11                /* r11 = 8*q */
    movq    %rcx, %r13              /* row i of X */
    movq    %r8,  %r14              /* row i of Y */
    xorl    %ebx, %ebx              /* i = 0 */
.La_row:
    vpxor   %xmm0, %xmm0, %xmm0     /* zero row i of X */
    xorl    %eax, %eax
.La_zv:
    cmpq    %r10, %rax
    jae     .La_zt
    vmovups %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .La_zv
.La_zt:
    cmpq    %rsi, %rax
    jae     .La_kinit
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .La_zt
.La_kinit:
    xorl    %ebp, %ebp              /* k = 0 */
.La_k:
    cmpq    %rdx, %rbp
    jae     .La_idone
    vbroadcastsd (%r14,%rbp,8), %ymm0   /* Y[i][k] */
    movq    %r9, %r15               /* row k of Z */
    xorl    %eax, %eax
.La_jv:
    cmpq    %r10, %rax
    jae     .La_jt
    vmovups (%r13,%rax,8), %ymm1
    vmulpd  (%r15,%rax,8), %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .La_jv
.La_jt:
    cmpq    %rsi, %rax
    jae     .La_kdone
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  (%r15,%rax,8), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .La_jt
.La_kdone:
    addq    %r11, %r15              /* next row of Z */
    incq    %rbp
    jmp     .La_k
.La_idone:
    addq    %r11, %r13              /* row i of X += 8*q */
    leaq    (%r14,%rdx,8), %r14     /* row i of Y += 8*r */
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .La_row

/* ================= F (nj x nl) = C (nj x nm) x D (nm x nl) ================= */
    movq    32(%rsp), %rdx          /* r = nm */
    movq    8(%rsp),  %rdi          /* p = nj */
    movq    24(%rsp), %rsi          /* q = nl */
    movq    136(%rsp), %rcx         /* X = F */
    movq    144(%rsp), %r8          /* Y = C */
    movq    152(%rsp), %r9          /* Z = D */

    movq    %rsi, %r10
    andq    $-4, %r10
    movq    %rsi, %r11
    shlq    $3, %r11
    movq    %rcx, %r13
    movq    %r8,  %r14
    xorl    %ebx, %ebx
.Lb_row:
    vpxor   %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
.Lb_zv:
    cmpq    %r10, %rax
    jae     .Lb_zt
    vmovups %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lb_zv
.Lb_zt:
    cmpq    %rsi, %rax
    jae     .Lb_kinit
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lb_zt
.Lb_kinit:
    xorl    %ebp, %ebp
.Lb_k:
    cmpq    %rdx, %rbp
    jae     .Lb_idone
    vbroadcastsd (%r14,%rbp,8), %ymm0
    movq    %r9, %r15
    xorl    %eax, %eax
.Lb_jv:
    cmpq    %r10, %rax
    jae     .Lb_jt
    vmovups (%r13,%rax,8), %ymm1
    vmulpd  (%r15,%rax,8), %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lb_jv
.Lb_jt:
    cmpq    %rsi, %rax
    jae     .Lb_kdone
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  (%r15,%rax,8), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lb_jt
.Lb_kdone:
    addq    %r11, %r15
    incq    %rbp
    jmp     .Lb_k
.Lb_idone:
    addq    %r11, %r13
    leaq    (%r14,%rdx,8), %r14
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .Lb_row

/* ================= G (ni x nl) = E (ni x nj) x F (nj x nl) ================= */
    movq    8(%rsp),  %rdx          /* r = nj */
    movq    0(%rsp),  %rdi          /* p = ni */
    movq    24(%rsp), %rsi          /* q = nl */
    movq    160(%rsp), %rcx         /* X = G */
    movq    40(%rsp),  %r8          /* Y = E */
    movq    136(%rsp), %r9          /* Z = F */

    movq    %rsi, %r10
    andq    $-4, %r10
    movq    %rsi, %r11
    shlq    $3, %r11
    movq    %rcx, %r13
    movq    %r8,  %r14
    xorl    %ebx, %ebx
.Lc_row:
    vpxor   %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
.Lc_zv:
    cmpq    %r10, %rax
    jae     .Lc_zt
    vmovups %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lc_zv
.Lc_zt:
    cmpq    %rsi, %rax
    jae     .Lc_kinit
    movq    $0, (%r13,%rax,8)
    incq    %rax
    jmp     .Lc_zt
.Lc_kinit:
    xorl    %ebp, %ebp
.Lc_k:
    cmpq    %rdx, %rbp
    jae     .Lc_idone
    vbroadcastsd (%r14,%rbp,8), %ymm0
    movq    %r9, %r15
    xorl    %eax, %eax
.Lc_jv:
    cmpq    %r10, %rax
    jae     .Lc_jt
    vmovups (%r13,%rax,8), %ymm1
    vmulpd  (%r15,%rax,8), %ymm0, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovups %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lc_jv
.Lc_jt:
    cmpq    %rsi, %rax
    jae     .Lc_kdone
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  (%r15,%rax,8), %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lc_jt
.Lc_kdone:
    addq    %r11, %r15
    incq    %rbp
    jmp     .Lc_k
.Lc_idone:
    addq    %r11, %r13
    leaq    (%r14,%rdx,8), %r14
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .Lc_row

/* ============================ epilogue ============================ */
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret
    .size mm3, .-mm3
