    .text
    .globl mm3

/* 
   void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
            const double *A, const double *B, double *F,
            const double *C, const double *D, double *G)
*/
mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments */
    movq    %rdi, 0(%rsp)          /* ni */
    movq    %rsi, 8(%rsp)          /* nj */
    movq    %rdx, 16(%rsp)         /* nk */
    movq    %rcx, 24(%rsp)         /* nl */
    movq    %r8, 32(%rsp)          /* nm */
    movq    %r9, 40(%rsp)          /* E */

    /* A, B, F, C, D, G will be loaded from stack */
    movq    56(%rsp), %rax         /* A */
    movq    64(%rsp), %rbx         /* B */
    movq    72(%rsp), %rcx         /* F */
    movq    80(%rsp), %rdx         /* C */
    movq    88(%rsp), %rsi         /* D */
    movq    96(%rsp), %rdi         /* G */

    /* Store pointers for later use */
    movq    %rax, 48(%rsp)         /* A */
    movq    %rbx, 56(%rsp)         /* B */
    movq    %rcx, 64(%rsp)         /* F */
    movq    %rdx, 72(%rsp)         /* C */
    movq    %rsi, 80(%rsp)         /* D */
    movq    %rdi, 88(%rsp)         /* G */

    /* Reload original registers we clobbered */
    movq    8(%rsp), %rsi          /* nj */
    movq    16(%rsp), %rdx         /* nk */
    movq    24(%rsp), %rcx         /* nl */
    movq    32(%rsp), %r8          /* nm */
    movq    40(%rsp), %r9          /* E */

    /* ------------------------------------------------------------ */
    /* 1. E = A * B : ni x nk times nk x nj -> ni x nj */
    /* p=ni, r=nk, q=nj */
    movq    0(%rsp), %rbp          /* ni (will use as row counter) */
    movq    16(%rsp), %r14         /* nk */
    movq    8(%rsp), %r15          /* nj */

    /* Prepare loop over rows of E */
    xorl    %ebx, %ebx             /* row index i = 0 */
.Louter_E:
    cmpq    %rbp, %rbx
    jge     .Ldone_E

    /* E row pointer = E + i*nj */
    movq    %rbx, %rax
    imulq   %r15, %rax              /* i*nj */
    leaq    (%r9,%rax,8), %r13      /* r13 = &E[i][0] */

    /* Zero out row E[i] : nj elements */
    xorl    %ecx, %ecx              /* j */
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero_E_vec:
    cmpq    %r15, %rcx
    jge     .Lzero_E_tail
    leaq    (%r13,%rcx,8), %rdx
    vmovupd %ymm0, (%rdx)
    addq    $4, %rcx
    jmp     .Lzero_E_vec
.Lzero_E_tail:
    /* scalar tail */
.Lzero_E_tail_loop:
    cmpq    %r15, %rcx
    jge     .Lzero_E_done
    movq    $0, (%r13,%rcx,8)
    incq    %rcx
    jmp     .Lzero_E_tail_loop
.Lzero_E_done:

    /* k loop : k = 0 .. nk-1 */
    xorl    %ecx, %ecx              /* k */
.Lk_E:
    cmpq    %r14, %rcx
    jge     .Lnext_E_row

    /* load A[i][k] */
    movq    48(%rsp), %rax          /* A */
    movq    %rbx, %rdx
    imulq   %r14, %rdx              /* i*nk */
    addq    %rcx, %rdx              /* i*nk + k */
    vbroadcastsd (%rax,%rdx,8), %ymm0

    /* Z row = B + k*nj */
    movq    56(%rsp), %rdx          /* B */
    movq    %rcx, %rsi
    imulq   %r15, %rsi              /* k*nj */
    leaq    (%rdx,%rsi,8), %r12     /* base of Z row k */

    /* inner j loop vector part : j=0 to q-4 step 4 */
    xorl    %eax, %eax              /* j */
.Lj_E_vec:
    cmpq    %r15, %rax
    jge     .Lj_E_tail

    /* load B[k][j..j+3] */
    vmovupd (%r12,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r13,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lj_E_vec

.Lj_E_tail:
.Lj_E_tail_loop:
    cmpq    %r15, %rax
    jge     .Lk_E_inc
    vmovsd  (%r12,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Lj_E_tail_loop

.Lk_E_inc:
    incq    %rcx
    jmp     .Lk_E

.Lnext_E_row:
    incq    %rbx
    jmp     .Louter_E
.Ldone_E:

    /* ------------------------------------------------------------ */
    /* 2. F = C * D : nj x nm times nm x nl -> nj x nl */
    /* p=nj, r=nm, q=nl */
    movq    8(%rsp), %rbp           /* nj */
    movq    32(%rsp), %r14          /* nm */
    movq    24(%rsp), %r15          /* nl */

    /* row i of F starts at F + i*nl, need pointer to F from stack */
    movq    64(%rsp), %r13          /* F */

    xorl    %ebx, %ebx              /* i = 0 */
.Louter_F:
    cmpq    %rbp, %rbx
    jge     .Ldone_F

    /* F row pointer = F + i*nl */
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%r13,%rax,8), %r12     /* r12 = &F[i][0] */

    /* Zero F[i] */
    xorl    %ecx, %ecx
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero_F_vec:
    cmpq    %r15, %rcx
    jge     .Lzero_F_tail
    vmovupd %ymm0, (%r12,%rcx,8)
    addq    $4, %rcx
    jmp     .Lzero_F_vec
.Lzero_F_tail:
.Lzero_F_tail_loop:
    cmpq    %r15, %rcx
    jge     .Lzero_F_done
    movq    $0, (%r12,%rcx,8)
    incq    %rcx
    jmp     .Lzero_F_tail_loop
.Lzero_F_done:

    /* k loop 0..nm-1 */
    xorl    %ecx, %ecx
.Lk_F:
    cmpq    %r14, %rcx
    jge     .Lnext_F_row

    /* load C[i][k] */
    movq    72(%rsp), %rax          /* C */
    movq    %rbx, %rdx
    imulq   %r14, %rdx              /* i*nm */
    addq    %rcx, %rdx              /* i*nm + k */
    vbroadcastsd (%rax,%rdx,8), %ymm0

    /* Z row = D + k*nl */
    movq    80(%rsp), %rdx          /* D */
    movq    %rcx, %rsi
    imulq   %r15, %rsi              /* k*nl */
    leaq    (%rdx,%rsi,8), %r13     /* base of Z row k */

    xorl    %eax, %eax              /* j */
.Lj_F_vec:
    cmpq    %r15, %rax
    jge     .Lj_F_tail
    vmovupd (%r13,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r12,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .Lj_F_vec

.Lj_F_tail:
.Lj_F_tail_loop:
    cmpq    %r15, %rax
    jge     .Lk_F_inc
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r12,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%rax,8)
    incq    %rax
    jmp     .Lj_F_tail_loop

.Lk_F_inc:
    incq    %rcx
    jmp     .Lk_F

.Lnext_F_row:
    incq    %rbx
    jmp     .Louter_F
.Ldone_F:

    /* ------------------------------------------------------------ */
    /* 3. G = E * F : ni x nj times nj x nl -> ni x nl */
    /* p=ni, r=nj, q=nl */
    movq    0(%rsp), %rbp           /* ni */
    movq    8(%rsp), %r14           /* nj */
    movq    24(%rsp), %r15          /* nl */

    /* G pointer */
    movq    88(%rsp), %r13          /* G */

    xorl    %ebx, %ebx              /* row i */
.Louter_G:
    cmpq    %rbp, %rbx
    jge     .Ldone_G

    /* G row = G + i*nl */
    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%r13,%rax,8), %r12     /* r12 = &G[i][0] */

    /* Zero G[i] */
    xorl    %ecx, %ecx
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero_G_vec:
    cmpq    %r15, %rcx
    jge     .Lzero_G_tail
    vmovupd %ymm0, (%r12,%rcx,8)
    addq    $4, %rcx
    jmp     .Lzero_G_vec
.Lzero_G_tail:
.Lzero_G_tail_loop:
    cmpq    %r15, %rcx
    jge     .Lzero_G_done
    movq    $0, (%r12,%rcx,8)
    incq    %rcx
    jmp     .Lzero_G_tail_loop
.Lzero_G_done:

    /* k loop 0..nj-1 */
    xorl    %ecx, %ecx
.Lk_G:
    cmpq    %r14, %rcx
    jge     .Lnext_G_row

    /* load E[i][k] */
    movq    40(%rsp), %rax          /* E */
    movq    %rbx, %rdx
    imulq   %r14, %rdx              /* i*nj */
    addq    %rcx, %rdx              /* i*nj + k */
    vbroadcastsd (%rax,%rdx,8), %ymm0

    /* Z row = F + k*nl */
    movq    64(%rsp), %rdx          /* F */
    movq    %rcx, %rsi
    imulq   %r15, %rsi              /* k*nl */
    leaq    (%rdx,%rsi,8), %r13     /* base of Z row k */

    xorl    %eax, %eax              /* j */
.Lj_G_vec:
    cmpq    %r15, %rax
    jge     .Lj_G_tail
    vmovupd (%r13,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r12,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r12,%rax,8)
    addq    $4, %rax
    jmp     .Lj_G_vec

.Lj_G_tail:
.Lj_G_tail_loop:
    cmpq    %r15, %rax
    jge     .Lk_G_inc
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r12,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%rax,8)
    incq    %rax
    jmp     .Lj_G_tail_loop

.Lk_G_inc:
    incq    %rcx
    jmp     .Lk_G

.Lnext_G_row:
    incq    %rbx
    jmp     .Louter_G
.Ldone_G:

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
