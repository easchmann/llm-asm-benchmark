/* mm3: G = (A*B) * (C*D)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B, double *F,
 *          const double *C, const double *D, double *G);
 *
 * Products:
 *   E[ni x nj] = A[ni x nk] * B[nk x nj]
 *   F[nj x nl] = C[nj x nm] * D[nm x nl]
 *   G[ni x nl] = E[ni x nj] * F[nj x nl]
 */

    .text
    .globl  mm3
    .type   mm3, @function

/*
 * Generic row-major matrix product kernel (expanded inline three times).
 *   Inputs (set by caller):
 *     r12 = M  (rows of output and rows of left operand)
 *     r13 = K  (inner dimension)
 *     r14 = N  (columns of output and columns of right operand)
 *     r15 = OUT pointer  (M x N, row-major)
 *     rbx = LEFT pointer (M x K, row-major)
 *     rbp = RIGHT pointer(K x N, row-major)
 *   Clobbers: rax, rcx, rdi, rsi, r8, r9, r10, xmm0, xmm1
 */
    .macro GEMM_BODY
        xorq    %r8, %r8                # i = 0
1:      cmpq    %r12, %r8
        jge     9f
        movq    %r8, %rax
        imulq   %r13, %rax              # rax = i*K
        movq    %r8, %rcx
        imulq   %r14, %rcx              # rcx = i*N
        xorq    %r9, %r9                # j = 0
2:      cmpq    %r14, %r9
        jge     3f
        xorpd   %xmm0, %xmm0            # acc = 0.0
        xorq    %r10, %r10              # k = 0
        movq    %r9, %rdi               # rdi = j + k*N (right index)
4:      cmpq    %r13, %r10
        jge     5f
        leaq    (%rax,%r10), %rsi       # rsi = i*K + k
        movsd   (%rbx,%rsi,8), %xmm1    # left[i][k]
        mulsd   (%rbp,%rdi,8), %xmm1    # * right[k][j]
        addsd   %xmm1, %xmm0
        addq    %r14, %rdi              # next k: += N
        incq    %r10
        jmp     4b
5:      leaq    (%rcx,%r9), %rsi        # rsi = i*N + j
        movsd   %xmm0, (%r15,%rsi,8)
        incq    %r9
        jmp     2b
3:      incq    %r8
        jmp     1b
9:
    .endm

mm3:
    /* Save callee-saved registers. Entry: 6 pushes + 96-byte frame. */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $96, %rsp

    /* Frame layout:
     *   0 ni   8 nj   16 nk   24 nl   32 nm   40 E
     *  48 A   56 B    64 F   72 C    80 D    88 G
     */
    movq    %rdi, 0(%rsp)
    movq    %rsi, 8(%rsp)
    movq    %rdx, 16(%rsp)
    movq    %rcx, 24(%rsp)
    movq    %r8, 32(%rsp)
    movq    %r9, 40(%rsp)

    /* Stack arguments: A is at entry_rsp+8 = rsp+152, then +8 each. */
    movq    152(%rsp), %rax
    movq    %rax, 48(%rsp)              # A
    movq    160(%rsp), %rax
    movq    %rax, 56(%rsp)              # B
    movq    168(%rsp), %rax
    movq    %rax, 64(%rsp)              # F
    movq    176(%rsp), %rax
    movq    %rax, 72(%rsp)              # C
    movq    184(%rsp), %rax
    movq    %rax, 80(%rsp)              # D
    movq    192(%rsp), %rax
    movq    %rax, 88(%rsp)              # G

    /* ---- E = A * B : M=ni, K=nk, N=nj ---- */
    movq    0(%rsp), %r12
    movq    16(%rsp), %r13
    movq    8(%rsp), %r14
    movq    40(%rsp), %r15
    movq    48(%rsp), %rbx
    movq    56(%rsp), %rbp
    GEMM_BODY

    /* ---- F = C * D : M=nj, K=nm, N=nl ---- */
    movq    8(%rsp), %r12
    movq    32(%rsp), %r13
    movq    24(%rsp), %r14
    movq    64(%rsp), %r15
    movq    72(%rsp), %rbx
    movq    80(%rsp), %rbp
    GEMM_BODY

    /* ---- G = E * F : M=ni, K=nj, N=nl ---- */
    movq    0(%rsp), %r12
    movq    8(%rsp), %r13
    movq    24(%rsp), %r14
    movq    88(%rsp), %r15
    movq    40(%rsp), %rbx
    movq    64(%rsp), %rbp
    GEMM_BODY

    /* Restore and return */
    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   mm3, .-mm3

    .section .note.GNU-stack,"",@progbits
