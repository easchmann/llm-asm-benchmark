/* mm3: G = (A*B) * (C*D)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B, double *F,
 *          const double *C, const double *D, double *G)
 *
 * E = A*B   (ni x nj)  = (ni x nk) * (nk x nj)
 * F = C*D   (nj x nl)  = (nj x nm) * (nm x nl)
 * G = E*F   (ni x nl)  = (ni x nj) * (nj x nl)
 */

    .text
    .globl  mm3
    .type   mm3, @function

/*
 * MATMUL Mslot, Kslot, Nslot, Xslot, Yslot, Zslot
 *   Z[i*N+j] = sum_k X[i*K+k] * Y[k*N+j]   for i < M, j < N
 *   Each argument is a memory operand (dimension or base pointer).
 *   Clobbers only caller-saved registers and xmm0/xmm1.
 *
 *   r8  = i          r9  = j          r10 = k
 *   r11 = X row ptr  rsi = Y col ptr  rax = Y walking ptr
 *   rdi = Z ptr      rcx = N*8 (Y row stride)
 */
    .macro MATMUL Mslot, Kslot, Nslot, Xslot, Yslot, Zslot
    movq    \Xslot, %r11
    movq    \Zslot, %rdi
    movq    \Nslot, %rcx
    shlq    $3, %rcx
    xorq    %r8, %r8
1:                                  /* row loop */
    cmpq    \Mslot, %r8
    jge     4f
    movq    \Yslot, %rsi
    xorq    %r9, %r9
2:                                  /* column loop */
    cmpq    \Nslot, %r9
    jge     3f
    xorpd   %xmm1, %xmm1
    xorq    %r10, %r10
    movq    %rsi, %rax
5:                                  /* inner product loop */
    movsd   (%r11,%r10,8), %xmm0
    mulsd   (%rax), %xmm0
    addsd   %xmm0, %xmm1
    addq    %rcx, %rax
    incq    %r10
    cmpq    \Kslot, %r10
    jl      5b
    movsd   %xmm1, (%rdi)
    addq    $8, %rdi
    addq    $8, %rsi
    incq    %r9
    jmp     2b
3:                                  /* end of row: advance X row pointer */
    movq    \Kslot, %rax
    shlq    $3, %rax
    addq    %rax, %r11
    incq    %r8
    jmp     1b
4:
    .endm

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $96, %rsp

    /* Local frame:
     *   0: ni   8: nj   16: nk   24: nl   32: nm   40: E
     *  48: A   56: B   64: F    72: C    80: D    88: G
     */
    movq    %rdi, 0(%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    movq    %r8, 32(%rsp)
    movq    %r9, 40(%rsp)
    movq    16(%rbp), %rax              /* A (7th arg) */
    movq    %rax, 48(%rsp)
    movq    24(%rbp), %rax              /* B */
    movq    %rax, 56(%rsp)
    movq    32(%rbp), %rax              /* F */
    movq    %rax, 64(%rsp)
    movq    40(%rbp), %rax              /* C */
    movq    %rax, 72(%rsp)
    movq    48(%rbp), %rax              /* D */
    movq    %rax, 80(%rsp)
    movq    56(%rbp), %rax              /* G */
    movq    %rax, 88(%rsp)

    /* E = A * B : (ni x nk)*(nk x nj) */
    MATMUL  0(%rsp), 16(%rsp), 8(%rsp), 48(%rsp), 56(%rsp), 40(%rsp)

    /* F = C * D : (nj x nm)*(nm x nl) */
    MATMUL  8(%rsp), 32(%rsp), 24(%rsp), 72(%rsp), 80(%rsp), 64(%rsp)

    /* G = E * F : (ni x nj)*(nj x nl) */
    MATMUL  0(%rsp), 8(%rsp), 24(%rsp), 40(%rsp), 64(%rsp), 88(%rsp)

    leave
    ret
    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
