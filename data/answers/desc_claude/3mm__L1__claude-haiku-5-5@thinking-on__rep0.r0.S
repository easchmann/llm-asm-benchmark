/* mm3: E = A*B, F = C*D, G = E*F (row-major, double precision)
 *
 * Arguments (System V AMD64):
 *   rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E,
 *   stack: A, B, F, C, D, G
 *
 * Plain scalar SSE2 (mulsd/addsd). No calls are made.
 */

        .text

/*
 * MATMUL M, K, N, X, Y, O
 *   Computes O[i][j] = sum_k X[i][k] * Y[k][j]
 *   for i < M, j < N, k < K, all row-major.
 *   Each argument is a memory operand holding the value/pointer.
 *   Uses rbx=M, r12=K, r13=N, r14=X, r15=Y, rbp=O,
 *   and scratch r8, r9, r10, rax, rdx, rsi, rdi, xmm0, xmm1.
 */
        .macro MATMUL M, K, N, X, Y, O
        mov     \M, %rbx
        mov     \K, %r12
        mov     \N, %r13
        mov     \X, %r14
        mov     \Y, %r15
        mov     \O, %rbp

        xor     %r8d, %r8d                  /* i = 0 */
.Lmi\@:
        cmp     %rbx, %r8
        jge     .Lmd\@
        xor     %r9d, %r9d                  /* j = 0 */
.Lmj\@:
        cmp     %r13, %r9
        jge     .Lmje\@
        xorpd   %xmm0, %xmm0                /* acc = 0 */
        mov     %r8, %rax
        imul    %r12, %rax                  /* i*K */
        lea     (%r14,%rax,8), %rsi         /* &X[i][0] */
        lea     (%r15,%r9,8), %rdi          /* &Y[0][j] */
        mov     %r13, %rdx
        shl     $3, %rdx                    /* Y row stride in bytes = N*8 */
        xor     %r10d, %r10d                /* k = 0 */
.Lmk\@:
        cmp     %r12, %r10
        jge     .Lmke\@
        movsd   (%rsi,%r10,8), %xmm1       /* X[i][k] */
        mulsd   (%rdi), %xmm1               /* * Y[k][j] */
        addsd   %xmm1, %xmm0
        add     %rdx, %rdi
        inc     %r10
        jmp     .Lmk\@
.Lmke\@:
        mov     %r8, %rax
        imul    %r13, %rax
        add     %r9, %rax                   /* i*N + j */
        movsd   %xmm0, (%rbp,%rax,8)
        inc     %r9
        jmp     .Lmj\@
.Lmje\@:
        inc     %r8
        jmp     .Lmi\@
.Lmd\@:
        .endm

        .globl  mm3
        .type   mm3, @function
mm3:
        /* Save callee-saved registers we use */
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $64, %rsp

        /* Keep scalar arguments in a local frame:
         *   0: ni  8: nj  16: nk  24: nl  32: nm  40: E
         * Stack args after the frame (entry offset 8 + 112 = 120):
         *   A=120  B=128  F=136  C=144  D=152  G=160
         */
        mov     %rdi, 0(%rsp)
        mov     %rsi, 8(%rsp)
        mov     %rdx, 16(%rsp)
        mov     %rcx, 24(%rsp)
        mov     %r8, 32(%rsp)
        mov     %r9, 40(%rsp)

        /* Phase 1: E (ni x nj) = A (ni x nk) * B (nk x nj) */
        MATMUL  0(%rsp), 16(%rsp), 8(%rsp), 120(%rsp), 128(%rsp), 40(%rsp)

        /* Phase 2: F (nj x nl) = C (nj x nm) * D (nm x nl) */
        MATMUL  8(%rsp), 32(%rsp), 24(%rsp), 144(%rsp), 152(%rsp), 136(%rsp)

        /* Phase 3: G (ni x nl) = E (ni x nj) * F (nj x nl) */
        MATMUL  0(%rsp), 8(%rsp), 24(%rsp), 40(%rsp), 136(%rsp), 160(%rsp)

        add     $64, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
