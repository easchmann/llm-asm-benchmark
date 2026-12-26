/* mm3.S -- x86-64, GNU as, AT&T syntax, System V AMD64 ABI
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G)
 *
 *   E = A * B      (ni x nj) = (ni x nk) * (nk x nj)
 *   F = C * D      (nj x nl) = (nj x nm) * (nm x nl)
 *   G = E * F      (ni x nl) = (ni x nj) * (nj x nl)
 *
 * Register allocation (after prologue):
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E (all preserved)
 *   rbx = i (row index)
 *   r13 = pointer to row i of X            (advances by 8*q per row)
 *   r14 = pointer to row i of Y            (advances by 8*r per row)
 *   r12 = base of Z
 *   r15 = pointer to row k of Z            (advances by 8*q per k)
 *   rbp = k (inner index)
 *   rax = j (column index)
 *   r10 = q & -4  (vector loop bound)
 *   ymm0 = broadcast of Y[i][k]
 *   ymm1 = constant zero (used to clear output rows)
 *   ymm2 = temporary
 *
 * Stack arguments after pushing 6 callee-saved registers (48 bytes):
 *   56(%rsp) = A, 64(%rsp) = B, 72(%rsp) = F,
 *   80(%rsp) = C, 88(%rsp) = D, 96(%rsp) = G
 */

    .text
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vxorpd  %ymm1, %ymm1, %ymm1        /* ymm1 = 0.0 for row clearing */

/* ------------------------------------------------------------------ */
/* Product 1: E = A * B                                               */
/*   p = ni (rdi), r = nk (rdx), q = nj (rsi)                         */
/*   X = E (r9), Y = A, Z = B                                         */
/* ------------------------------------------------------------------ */
    movq    56(%rsp), %r14             /* Y = A */
    movq    64(%rsp), %r12             /* Z = B */
    movq    %r9, %r13                  /* X = E */
    movq    %rsi, %r10
    andq    $-4, %r10                  /* r10 = nj & -4 */
    xorl    %ebx, %ebx                 /* i = 0 */
.L1_row:
    cmpq    %rdi, %rbx
    jge     .L1_done
    /* clear row i of X (q elements) */
    xorl    %eax, %eax
.L1_zv:
    cmpq    %r10, %rax
    jge     .L1_zs
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L1_zv
.L1_zs:
    cmpq    %rsi, %rax
    jge     .L1_zend
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .L1_zs
.L1_zend:
    /* accumulate over k */
    xorl    %ebp, %ebp                 /* k = 0 */
    movq    %r12, %r15                 /* Z row pointer = Z */
.L1_k:
    cmpq    %rdx, %rbp
    jge     .L1_next
    vbroadcastsd (%r14,%rbp,8), %ymm0  /* ymm0 = Y[i][k] */
    xorl    %eax, %eax                 /* j = 0 */
.L1_jv:
    cmpq    %r10, %rax
    jge     .L1_js
    vmovupd (%r15,%rax,8), %ymm2       /* Z[k][j..j+3] */
    vmulpd  %ymm2, %ymm0, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L1_jv
.L1_js:
    cmpq    %rsi, %rax
    jge     .L1_jend
    vmovsd  (%r15,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .L1_js
.L1_jend:
    incq    %rbp
    leaq    (%r15,%rsi,8), %r15        /* next row of Z (q = nj) */
    jmp     .L1_k
.L1_next:
    incq    %rbx
    leaq    (%r13,%rsi,8), %r13        /* next row of X (q = nj) */
    leaq    (%r14,%rdx,8), %r14        /* next row of Y (r = nk) */
    jmp     .L1_row
.L1_done:

/* ------------------------------------------------------------------ */
/* Product 2: F = C * D                                               */
/*   p = nj (rsi), r = nm (r8), q = nl (rcx)                          */
/*   X = F, Y = C, Z = D                                              */
/* ------------------------------------------------------------------ */
    movq    80(%rsp), %r14             /* Y = C */
    movq    88(%rsp), %r12             /* Z = D */
    movq    72(%rsp), %r13             /* X = F */
    movq    %rcx, %r10
    andq    $-4, %r10                  /* r10 = nl & -4 */
    xorl    %ebx, %ebx                 /* i = 0 */
.L2_row:
    cmpq    %rsi, %rbx
    jge     .L2_done
    xorl    %eax, %eax
.L2_zv:
    cmpq    %r10, %rax
    jge     .L2_zs
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L2_zv
.L2_zs:
    cmpq    %rcx, %rax
    jge     .L2_zend
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .L2_zs
.L2_zend:
    xorl    %ebp, %ebp
    movq    %r12, %r15
.L2_k:
    cmpq    %r8, %rbp
    jge     .L2_next
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax
.L2_jv:
    cmpq    %r10, %rax
    jge     .L2_js
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L2_jv
.L2_js:
    cmpq    %rcx, %rax
    jge     .L2_jend
    vmovsd  (%r15,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .L2_js
.L2_jend:
    incq    %rbp
    leaq    (%r15,%rcx,8), %r15        /* next row of Z (q = nl) */
    jmp     .L2_k
.L2_next:
    incq    %rbx
    leaq    (%r13,%rcx,8), %r13        /* next row of X (q = nl) */
    leaq    (%r14,%r8,8), %r14         /* next row of Y (r = nm) */
    jmp     .L2_row
.L2_done:

/* ------------------------------------------------------------------ */
/* Product 3: G = E * F                                               */
/*   p = ni (rdi), r = nj (rsi), q = nl (rcx)                         */
/*   X = G, Y = E (r9), Z = F                                         */
/* ------------------------------------------------------------------ */
    movq    %r9, %r14                  /* Y = E */
    movq    72(%rsp), %r12             /* Z = F */
    movq    96(%rsp), %r13             /* X = G */
    movq    %rcx, %r10
    andq    $-4, %r10                  /* r10 = nl & -4 */
    xorl    %ebx, %ebx                 /* i = 0 */
.L3_row:
    cmpq    %rdi, %rbx
    jge     .L3_done
    xorl    %eax, %eax
.L3_zv:
    cmpq    %r10, %rax
    jge     .L3_zs
    vmovupd %ymm1, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L3_zv
.L3_zs:
    cmpq    %rcx, %rax
    jge     .L3_zend
    vmovsd  %xmm1, (%r13,%rax,8)
    incq    %rax
    jmp     .L3_zs
.L3_zend:
    xorl    %ebp, %ebp
    movq    %r12, %r15
.L3_k:
    cmpq    %rsi, %rbp
    jge     .L3_next
    vbroadcastsd (%r14,%rbp,8), %ymm0
    xorl    %eax, %eax
.L3_jv:
    cmpq    %r10, %rax
    jge     .L3_js
    vmovupd (%r15,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm0, %ymm2
    vaddpd  (%r13,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L3_jv
.L3_js:
    cmpq    %rcx, %rax
    jge     .L3_jend
    vmovsd  (%r15,%rax,8), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm2
    vaddsd  (%r13,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .L3_js
.L3_jend:
    incq    %rbp
    leaq    (%r15,%rcx,8), %r15        /* next row of Z (q = nl) */
    jmp     .L3_k
.L3_next:
    incq    %rbx
    leaq    (%r13,%rcx,8), %r13        /* next row of X (q = nl) */
    leaq    (%r14,%rsi,8), %r14        /* next row of Y (r = nj) */
    jmp     .L3_row
.L3_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
