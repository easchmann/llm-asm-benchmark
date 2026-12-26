/* mm3: G = (A * B) * (C * D) using E and F as intermediates */
    .text
    .globl mm3

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Retrieve stack arguments */
    movq    56(%rsp), %r10   /* A */
    movq    64(%rsp), %r11   /* B */
    movq    72(%rsp), %r12   /* F */
    movq    80(%rsp), %r13   /* C */
    movq    88(%rsp), %r14   /* D */
    movq    96(%rsp), %r15   /* G */

    /* ------------------------------------------------------------------ */
    /* E = A * B   (ni x nk) * (nk x nj)  => E is ni x nj                  */
    /* ------------------------------------------------------------------ */
    movq    %rdi, %rbx       /* i = 0 .. ni-1 */
    xorl    %ebx, %ebx
.Lloop_i_AB:
    cmpq    %rdi, %rbx
    jge     .Lend_AB

    /* Zero row i of E: ni rows, nj columns */
    xorl    %eax, %eax
    movq    %rdi, %r10       /* r10 = ni (reload) */
    movq    %rsi, %r11       /* r11 = nj */
    movq    %r9, %r12        /* E */
    imulq   %r11, %rbx       /* i * nj offset */
    leaq    (%r9,%rbx,8), %r13  /* row pointer */
    movq    %r13, %r15
    xorl    %eax, %eax
.Lzero_row_AB:
    cmpq    %r11, %rax
    jge     .Lzero_done_AB
    movl    $0, (%r15,%rax,8)
    incq    %rax
    jmp     .Lzero_row_AB
.Lzero_done_AB:

    /* Actual multiply accumulate */
    xorl    %ebp, %ebp       /* k = 0 */
.Lloop_k_AB:
    cmpq    %rdx, %rbp       /* nk */
    jge     .Lnext_i_AB

    /* broadcast A[i][k] */
    movq    %rdx, %r10       /* nk */
    imulq   %r10, %rbx       /* i*nk + k */
    addq    %rbp, %rbx
    vbroadcastsd (%r8,%rbx,8), %ymm0

    /* load Z row = B[k][*] */
    movq    %r11, %r14       /* nj */
    imulq   %rbp, %r14       /* k*nj */
    leaq    (%r11,%r14,8), %r15  /* B + ... */

    /* vector part: j = 0; j < nj & ~3 */
    movq    %r11, %r10
    andq    $-4, %r10
    xorl    %eax, %eax
.Lvec_AB:
    cmpq    %r10, %rax
    jge     .Ltail_AB
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lvec_AB
.Ltail_AB:
    cmpq    %r11, %rax
    jge     .Ldone_AB
    movsd   (%r15,%rax,8), %xmm1
    vmovddup %xmm0, %xmm1
    mulsd   %xmm1, %xmm1
    addsd   (%r13,%rax,8), %xmm1
    movsd   %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Ltail_AB
.Ldone_AB:
    incq    %rbp
    jmp     .Lloop_k_AB

.Lnext_i_AB:
    incq    %rbx
    jmp     .Lloop_i_AB
.Lend_AB:
    vzeroupper

    /* ------------------------------------------------------------------ */
    /* F = C * D   (nj x nm) * (nm x nl)  => F is nj x nl                  */
    /* ------------------------------------------------------------------ */
    movq    %rsi, %rbx       /* i = 0..nj-1 */
    xorl    %ebx, %ebx
.Lloop_i_CD:
    cmpq    %rsi, %rbx
    jge     .Lend_CD

    /* Zero row i of F */
    movq    %rcx, %r11       /* nl */
    movq    %r12, %r13       /* F */
    imulq   %r11, %rbx       /* i*nl */
    leaq    (%r12,%rbx,8), %r13
    movq    %r13, %r15
    xorl    %eax, %eax
.Lzero_row_CD:
    cmpq    %r11, %rax
    jge     .Lzero_done_CD
    movl    $0, (%r15,%rax,8)
    incq    %rax
    jmp     .Lzero_row_CD
.Lzero_done_CD:

    xorl    %ebp, %ebp       /* k */
.Lloop_k_CD:
    cmpq    %r8, %rbp
    jge     .Lnext_i_CD

    /* broadcast C[i][k] */
    movq    %r8, %r10
    imulq   %r10, %rbx       /* i*nm + k */
    addq    %rbp, %rbx
    vbroadcastsd (%r13,%rbx,8), %ymm0

    /* Z row = D[k][*] */
    movq    %r11, %r14
    imulq   %rbp, %r14       /* k*nl */
    leaq    (%r14,%r14,8), %r15 /* actually use D */
    movq    %r14, %r15
    /* r15 now holds D + k*nl */
    leaq    (%r14,%r14,8), %r15
    /* Actually D is in %r14 pointer? We need to reload C and D after they were used. */
    movq    80(%rsp), %r13   /* C */
    movq    88(%rsp), %r14   /* D */
    imulq   %r8, %rbx
    addq    %rbp, %rbx
    leaq    (%r13,%rbx,8), %r10   /* C row */
    vbroadcastsd (%r10), %ymm0

    /* D row */
    movq    %r11, %r15
    imulq   %rbp, %r15
    leaq    (%r14,%r15,8), %r15

    /* vector */
    movq    %r11, %r10
    andq    $-4, %r10
    xorl    %eax, %eax
.Lvec_CD:
    cmpq    %r10, %rax
    jge     .Ltail_CD
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lvec_CD
.Ltail_CD:
    cmpq    %r11, %rax
    jge     .Ldone_CD
    movsd   (%r15,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r13,%rax,8), %xmm1
    movsd   %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Ltail_CD
.Ldone_CD:
    incq    %rbp
    jmp     .Lloop_k_CD

.Lnext_i_CD:
    incq    %rbx
    jmp     .Lloop_i_CD
.Lend_CD:
    vzeroupper

    /* ------------------------------------------------------------------ */
    /* G = E * F   (ni x nj) * (nj x nl)  => G is ni x nl                  */
    /* ------------------------------------------------------------------ */
    movq    %rdi, %rbx
    xorl    %ebx, %ebx
.Lloop_i_EF:
    cmpq    %rdi, %rbx
    jge     .Lend_EF

    /* Zero row of G */
    movq    %rcx, %r11       /* nl */
    movq    %r15, %r13       /* G */
    /* But r15 holds G from stack; reload */
    movq    96(%rsp), %r13
    imulq   %r11, %rbx
    leaq    (%r13,%rbx,8), %r13
    movq    %r13, %r15
    xorl    %eax, %eax
.Lzero_row_EF:
    cmpq    %r11, %rax
    jge     .Lzero_done_EF
    movl    $0, (%r15,%rax,8)
    incq    %rax
    jmp     .Lzero_row_EF
.Lzero_done_EF:

    xorl    %ebp, %ebp   /* k = 0..nj-1 */
.Lloop_k_EF:
    cmpq    %rsi, %rbp
    jge     .Lnext_i_EF

    /* broadcast E[i][k] */
    movq    %rsi, %r10
    imulq   %r10, %rbx
    addq    %rbp, %rbx
    leaq    (%r9,%rbx,8), %r10
    vbroadcastsd (%r10), %ymm0

    /* F row: k * nl */
    movq    %r11, %r15
    imulq   %rbp, %r15
    movq    72(%rsp), %r14   /* F */
    leaq    (%r14,%r15,8), %r15

    /* vector */
    movq    %r11, %r10
    andq    $-4, %r10
    xorl    %eax, %eax
.Lvec_EF:
    cmpq    %r10, %rax
    jge     .Ltail_EF
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lvec_EF
.Ltail_EF:
    cmpq    %r11, %rax
    jge     .Ldone_EF
    movsd   (%r15,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r13,%rax,8), %xmm1
    movsd   %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .Ltail_EF
.Ldone_EF:
    incq    %rbp
    jmp     .Lloop_k_EF

.Lnext_i_EF:
    incq    %rbx
    jmp     .Lloop_i_EF
.Lend_EF:
    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
