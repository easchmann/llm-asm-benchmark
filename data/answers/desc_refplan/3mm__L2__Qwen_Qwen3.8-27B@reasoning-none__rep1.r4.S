    .text
    .globl mm3
    .type mm3, @function

mm3:
    /* System V calling convention:
       rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
       stack: A, B, F, C, D, G (each 8 bytes)
    */

    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    /* After 6 pushes:
       rsp+0:  rbp
       rsp+8:  r12
       rsp+16: r13
       rsp+24: r14
       rsp+32: r15
       rsp+40: rbx
       rsp+48: A
       rsp+56: B
       rsp+64: F
       rsp+72: C
       rsp+80: D
       rsp+88: G
    */

    /* Save sizes in callee-saved/other registers */
    movq    %rdi, %r10               /* ni */
    movq    %rsi, %r11               /* nj */
    movq    %rdx, %r12               /* nk */
    movq    %rcx, %r13               /* nl */
    movq    %r8,  %r14               /* nm */
    movq    %r9,  %r15               /* E */

    /* Load pointers from stack */
    movq    48(%rsp), %rbx           /* A */
    movq    56(%rsp), %rcx           /* B */
    movq    64(%rsp), %rdx           /* F */
    movq    72(%rsp), %rsi           /* C */
    movq    80(%rsp), %r8            /* D */
    movq    88(%rsp), %r9            /* G */

    /* At this point:
       r10 = ni, r11 = nj, r12 = nk, r13 = nl, r14 = nm, r15 = E
       rbx = A, rcx = B, rdx = F, rsi = C, r8 = D, r9 = G
    */

    /* ============ Product 1: E = A * B ============ */
    /* E(ni x nj) = A(ni x nk) * B(nk x nj) */
    /* p = ni (r10), r = nk (r12), q = nj (r11) */

    movq    $0, %rax
.L1i:
    cmpq    %r10, %rax
    jge     .L1d

    /* rsi = &E[i,0] = r15 + i*nj */
    imulq   %r11, %rcx
    leaq    (%r15, %rcx, 8), %rsi

    /* rdx = &A[i,0] = rbx + i*nk */
    imulq   %r12, %rcx
    leaq    (%rbx, %rcx, 8), %rdx

    /* Zero E[i,*] (nj elements) */
    movq    %r11, %r12
.L1z:
    testq   %r12, %r12
    jz      .L1zd
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %r12
    jmp     .L1z
.L1zd:

    /* k loop */
    movq    $0, %rbp
.L1k:
    cmpq    %r12, %rbp
    jge     .L1kd

    /* val = A[i,k] */
    leaq    (%rdx, %rbp, 8), %r13
    movsd   (%r13), %xmm0

    /* row_B = B + k*nj */
    imulq   %r11, %r13
    leaq    (%rcx, %r13, 8), %r13

    /* j loop: for j in 0..nj-1, E[i,j] += val * B[k,j] */
    movq    %r11, %r14
    leaq    (%r15, %r11, 8), %r15    /* save: we'll use r15 as temp, need to reload E base */
    /* Actually, let's use a different approach. Let me save E base properly. */

    /* Restart this section with clearer register usage */
    /* Let me save E base to a stack location or use a different register */

    /* I'll reload E base each time from r15 (but r15 was used above as E base) */
    /* Wait, r15 IS E base. Let me restructure. */

    /* Clear the broken code above and restart */

    /* Actually, let me just redo this properly from scratch. */

    /* I'll use the following register convention for each product:
       - rax: row index i
       - rbx: base pointer of Y (first matrix)
       - rcx: base pointer of Z (second matrix)
       - rdx: base pointer of X (result matrix)
       - rsi: base pointer (varies)
       - r8: base pointer (varies)
       - r9: base pointer (varies)
       - r10: p (rows of X)
       - r11: q (columns of X)
       - r12: r (inner dimension)
       - rbp: k index
       - r13: temp (row of Z or similar)
       - r14: j count / temp
    */

    /* This is getting complicated. Let me just write a clean scalar implementation. */

    /* Clean implementation - Product 1: E = A * B */

    /* r15 = E, rbx = A, rcx = B
       r10 = ni, r11 = nj, r12 = nk */

    movq    $0, %rax
.L1i:
    cmpq    %r10, %rax
    jge     .L1d

    /* rsi = &E[i,0] */
    imulq   %r11, %rcx
    leaq    (%r15, %rcx, 8), %rsi

    /* rdx = &A[i,0] */
    imulq   %r12, %rcx
    leaq    (%rbx, %rcx, 8), %rdx

    /* Zero E[i,*] */
    movq    %r11, %r14
.L1z:
    testq   %r14, %r14
    jz      .L1zd
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %r14
    jmp     .L1z
.L1zd:

    /* k loop */
    movq    $0, %rbp
.L1k:
    cmpq    %r12, %rbp
    jge     .L1kd

    /* val = A[i,k] */
    leaq    (%rdx, %rbp, 8), %r13
    movsd   (%r13), %xmm0

    /* row_B = &B[k,0] */
    imulq   %r11, %r13
    leaq    (%rcx, %r13, 8), %r13

    /* row_E = &E[i,0] (reload) */
    imulq   %r11, %r14
    leaq    (%r15, %r14, 8), %r14

    /* j loop */
    movq    %r11, %rax
.L1j:
    testq   %rax, %rax
    jz      .L1jd
    movsd   (%r14), %xmm1
    movsd   (%r13), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r14)
    addq    $8, %r14
    addq    $8, %r13
    decq    %rax
    jmp     .L1j
.L1jd:

    incq    %rbp
    jmp     .L1k
.L1kd:

    incq    %rax
    jmp     .L1i
.L1d:

    /* ============ Product 2: F = C * D ============ */
    /* F(nj x nl) = C(nj x nm) * D(nm x nl) */
    /* rsi = C, r8 = D, rdx = F
       r11 = nj, r13 = nl, r14 = nm */

    movq    $0, %rax
.L2i:
    cmpq    %r11, %rax
    jge     .L2d

    /* r15 = &F[i,0] = rdx + i*nl */
    imulq   %r13, %rcx
    leaq    (%rdx, %rcx, 8), %r15

    /* r12 = &C[i,0] = rsi + i*nm */
    imulq   %r14, %rcx
    leaq    (%rsi, %rcx, 8), %r12

    /* Zero F[i,*] (nl elements) */
    movq    %r13, %r14
.L2z:
    testq   %r14, %r14
    jz      .L2zd
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r15)
    addq    $8, %r15
    decq    %r14
    jmp     .L2z
.L2zd:

    /* k loop */
    movq    $0, %rbp
.L2k:
    cmpq    %r14, %rbp
    jge     .L2kd

    /* val = C[i,k] */
    leaq    (%r12, %rbp, 8), %r13
    movsd   (%r13), %xmm0

    /* row_D = &D[k,0] = r8 + k*nl */
    imulq   %r13, %r13
    leaq    (%r8, %r13, 8), %r13

    /* row_F = &F[i,0] (reload) */
    imulq   %r13, %r14
    leaq    (%rdx, %r14, 8), %r14

    /* j loop */
    movq    %r13, %rax
.L2j:
    testq   %rax, %rax
    jz      .L2jd
    movsd   (%r14), %xmm1
    movsd   (%r13), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r14)
    addq    $8, %r14
    addq    $8, %r13
    decq    %rax
    jmp     .L2j
.L2jd:

    incq    %rbp
    jmp     .L2k
.L2kd:

    incq    %rax
    jmp     .L2i
.L2d:

    /* ============ Product 3: G = E * F ============ */
    /* G(ni x nl) = E(ni x nj) * F(nj x nl) */
    /* r15 = E, rdx = F, r9 = G
       r10 = ni, r11 = nj, r13 = nl */

    movq    $0, %rax
.L3i:
    cmpq    %r10, %rax
    jge     .L3d

    /* rsi = &G[i,0] = r9 + i*nl */
    imulq   %r13, %rcx
    leaq    (%r9, %rcx, 8), %rsi

    /* r12 = &E[i,0] = r15 + i*nj */
    imulq   %r11, %rcx
    leaq    (%r15, %rcx, 8), %r12

    /* Zero G[i,*] (nl elements) */
    movq    %r13, %r14
.L3z:
    testq   %r14, %r14
    jz      .L3zd
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %r14
    jmp     .L3z
.L3zd:

    /* k loop */
    movq    $0, %rbp
.L3k:
    cmpq    %r11, %rbp
    jge     .L3kd

    /* val = E[i,k] */
    leaq    (%r12, %rbp, 8), %r13
    movsd   (%r13), %xmm0

    /* row_F = &F[k,0] = rdx + k*nl */
    imulq   %r13, %r13
    leaq    (%rdx, %r13, 8), %r13

    /* row_G = &G[i,0] (reload) */
    imulq   %r13, %r14
    leaq    (%r9, %r14, 8), %r14

    /* j loop */
    movq    %r13, %rax
.L3j:
    testq   %rax, %rax
    jz      .L3jd
    movsd   (%r14), %xmm1
    movsd   (%r13), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   %xmm2, %xmm1
    movsd   %xmm1, (%r14)
    addq    $8, %r14
    addq    $8, %r13
    decq    %rax
    jmp     .L3j
.L3jd:

    incq    %rbp
    jmp     .L3k
.L3kd:

    incq    %rax
    jmp     .L3i
.L3d:

    vzeroupper
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
    .size mm3, .-mm3
