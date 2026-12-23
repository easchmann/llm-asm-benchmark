/* mm3.S
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 * Computes:
 *   E = A * B      (ni x nk) * (nk x nj)  -> ni x nj
 *   F = C * D      (nj x nm) * (nm x nl)  -> nj x nl
 *   G = E * F      (ni x nj) * (nj x nl)  -> ni x nl
 *
 * All matrices row-major. E and F are used as scratch. No calls, no AVX-512.
 *
 * Stack frame (built at entry, offsets from %rsp):
 *   0(%rsp)  nm      24(%rsp) ni      96(%rsp)  A
 *   8(%rsp)  nl      32(%rsp) E       104(%rsp) B
 *  16(%rsp)  nj      112(%rsp) F      120(%rsp) C
 *                    128(%rsp) D      136(%rsp) G
 */

    .text
    .globl mm3
    .type mm3, @function

/* GEMM OUT(MxN) = A(MxK) * B(KxN), row-major, computed row-by-row:
 * for each output row: zero it, then for each k add A[i][k] * (row k of B)
 * onto it (AXPY), vectorized 4 doubles at a time with AVX, scalar tail.
 * Same summation order over k as the reference loops.                     */
.macro GEMM M, N, K, OUT, A, B
    movq \M, %rbx                /* i = M (output row counter, counts down) */
    movq \N, %r12                /* N                                       */
    movq \K, %r13                /* K (k counter, counts down)              */
    movq \OUT, %r14              /* Out base (advances one row per i)       */
    movq \A, %rsi                /* A row pointer (advances 8 bytes per k)  */
    movq \B, %rbp                /* B base                                  */
.Li\@:
    /* zero the current output row: N doubles at (%r14) */
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r12, %rcx
    movq %r14, %rdi
.Lzv\@:
    cmpq $4, %rcx
    jl .Lzs\@
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    subq $4, %rcx
    jmp .Lzv\@
.Lzs\@:
    testq %rcx, %rcx
    jz .Lzd\@
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jmp .Lzs\@
.Lzd\@:
    movq %rbp, %r8               /* r8 = pointer to current row of B        */
.Lk\@:
    vbroadcastsd (%rsi), %ymm0   /* ymm0 = A[i][k] (broadcast to 4 lanes)   */
    addq $8, %rsi
    movq %r12, %r9               /* r9 = remaining column count             */
    movq %r14, %rdx              /* rdx = current output row pointer        */
.Ljv\@:
    cmpq $4, %r9
    jl .Ljs\@
    vmovupd (%rdx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1   /* A[i][k] * B[k][j..j+3]                  */
    vaddpd (%r8), %ymm1, %ymm1   /* accumulate into row                     */
    vmovupd %ymm1, (%rdx)
    addq $32, %rdx
    addq $32, %r8
    subq $4, %r9
    jmp .Ljv\@
.Ljs\@:
    testq %r9, %r9
    jz .Ljd\@
    vmovsd (%rdx), %xmm1
    vmulsd (%r8), %xmm0, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    addq $8, %rdx
    addq $8, %r8
    decq %r9
    jmp .Ljs\@
.Ljd\@:
    decq %r13
    jnz .Lk\@                    /* next k (r8 now at start of next B row)  */
    leaq (%r14,%r12,8), %r14     /* advance to next output row              */
    decq %rbx
    jnz .Li\@                    /* next i (rsi now at start of next A row) */
.endm

mm3:
    /* save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* stash register-passed values we need later */
    pushq %r9                    /* E                     -> 32(%rsp) */
    pushq %rdi                   /* ni                    -> 24(%rsp) */
    pushq %rsi                   /* nj                    -> 16(%rsp) */
    pushq %rcx                   /* nl                    ->  8(%rsp) */
    pushq %r8                    /* nm                    ->  0(%rsp) */

    /* Argument positions on the stack after the 11 pushes:
       96(%rsp)=A  104(%rsp)=B  112(%rsp)=F  120(%rsp)=C  128(%rsp)=D  136(%rsp)=G */

    /* E = A * B : (ni x nk) * (nk x nj) */
    GEMM 24(%rsp), 16(%rsp), %rdx, %r9, 96(%rsp), 104(%rsp)

    /* F = C * D : (nj x nm) * (nm x nl) */
    GEMM 16(%rsp), 8(%rsp), 0(%rsp), 112(%rsp), 120(%rsp), 128(%rsp)

    /* G = E * F : (ni x nj) * (nj x nl) */
    GEMM 24(%rsp), 8(%rsp), 16(%rsp), 136(%rsp), 32(%rsp), 112(%rsp)

    /* restore stashed registers */
    popq %r8
    popq %rcx
    popq %rsi
    popq %rdi
    popq %r9

    /* restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
