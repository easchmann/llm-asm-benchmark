    .text
    .globl  lu
    .type   lu, @function

/*
 * long lu(long n, double *A, long *ipiv)
 *   rdi = n, rsi = A, rdx = ipiv
 *
 * LU factorisation with partial pivoting of a row-major n x n matrix.
 * Element (i,j) is A[i*n+j].  On return A holds L (strictly below the
 * diagonal, unit diagonal implied) and U (on and above the diagonal).
 * ipiv[k] is the pivot row chosen at step k (smallest index attaining
 * the maximum absolute value in column k over rows k..n-1).
 * Returns k+1 for the first step whose pivot was exactly zero, else 0.
 *
 * Register allocation:
 *   r8  = n            r9  = A           r10 = ipiv
 *   r11 = n*8          r12 = k           rax = return value
 *   r13 = &A[k*n]      r14 = &A[k*n+k]   r15 = &A[p*n]
 *   rbx = p / k+1      rcx,rdx,rsi,rdi,rbp = scratch
 *   xmm5 = |.| mask    xmm6 = 0.0        xmm7 = pivot
 *   ymm2 = broadcast multiplier
 */
lu:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8                   /* n     */
    movq    %rsi, %r9                   /* A     */
    movq    %rdx, %r10                  /* ipiv  */

    xorl    %eax, %eax                  /* return 0 (no zero pivot yet) */

    leaq    0(,%r8,8), %r11             /* r11 = n*8, row stride in bytes */

    movq    $0x7fffffffffffffff, %rcx
    movq    %rcx, %xmm5                 /* absolute-value mask */
    xorpd   %xmm6, %xmm6                /* 0.0 */

    xorl    %r12d, %r12d                /* k = 0 */

/* ======================= loop over steps k ========================= */
.Lk_loop:
    cmpq    %r8, %r12
    jge     .Ldone

    movq    %r12, %rcx
    imulq   %r11, %rcx                  /* k * n * 8 */
    leaq    (%r9,%rcx), %r13            /* r13 = &A[k*n]   */
    leaq    (%r13,%r12,8), %r14         /* r14 = &A[k*n+k] */

/* ---- pivot search: p = smallest i >= k maximising |A[i*n+k]| ------- */
    movq    %r12, %rbx                  /* p = k */
    movsd   (%r14), %xmm0
    andpd   %xmm5, %xmm0                /* best = |A[k][k]| */

    movq    %r12, %rcx                  /* i = k   */
    movq    %r14, %rsi                  /* &A[i*n+k] */
.Lpiv_loop:
    incq    %rcx
    cmpq    %r8, %rcx
    jge     .Lpiv_done
    addq    %r11, %rsi
    movsd   (%rsi), %xmm1
    andpd   %xmm5, %xmm1
    comisd  %xmm0, %xmm1                /* strict > keeps smallest index */
    jbe     .Lpiv_loop
    movapd  %xmm1, %xmm0
    movq    %rcx, %rbx
    jmp     .Lpiv_loop
.Lpiv_done:

    movq    %rbx, (%r10,%r12,8)         /* ipiv[k] = p */

/* ---- &A[p*n] and the pivot value ---------------------------------- */
    movq    %rbx, %rcx
    imulq   %r11, %rcx
    leaq    (%r9,%rcx), %r15            /* r15 = &A[p*n] */

    movsd   (%r15,%r12,8), %xmm7        /* pivot = A[p][k] */
    ucomisd %xmm6, %xmm7
    jp      .Lnonzero                   /* NaN: not zero */
    jne     .Lnonzero

/* ---- zero pivot: record first occurrence, skip swap and update ----- */
    testq   %rax, %rax
    jnz     .Lnext_k
    leaq    1(%r12), %rax               /* return value = k+1 */
    jmp     .Lnext_k

.Lnonzero:
/* ---- interchange rows k and p (full rows, columns 0..n-1) ---------- */
    cmpq    %r12, %rbx
    je      .Lno_swap
    xorl    %ecx, %ecx
.Lswap_loop:
    movsd   (%r13,%rcx,8), %xmm0
    movsd   (%r15,%rcx,8), %xmm1
    movsd   %xmm1, (%r13,%rcx,8)
    movsd   %xmm0, (%r15,%rcx,8)
    incq    %rcx
    cmpq    %r8, %rcx
    jl      .Lswap_loop
.Lno_swap:

/* ---- trailing submatrix update ------------------------------------ */
    leaq    1(%r12), %rbx               /* rbx = k+1 */
    cmpq    %r8, %rbx
    jge     .Lnext_k                    /* last column: nothing to do */

    movq    %r8, %rbp
    subq    %rbx, %rbp                  /* rbp = n-k-1 = inner length */

    movq    %rbx, %rcx                  /* i = k+1 */
    leaq    (%r14,%r11), %rsi           /* rsi = &A[i*n+k] */

.Li_loop:
    movsd   (%rsi), %xmm0
    divsd   %xmm7, %xmm0                /* l = A[i][k] / pivot */
    movsd   %xmm0, (%rsi)

    vbroadcastsd %xmm0, %ymm2

    leaq    8(%rsi), %rdi               /* &A[i][k+1] */
    leaq    8(%r14), %r13               /* &A[k][k+1] */
    movq    %rbp, %rdx                  /* remaining count */

    cmpq    $4, %rdx
    jl      .Lj_tail
.Lj_vec:
    vmovupd (%r13), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vmovupd (%rdi), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi)
    addq    $32, %r13
    addq    $32, %rdi
    subq    $4, %rdx
    cmpq    $4, %rdx
    jge     .Lj_vec

.Lj_tail:
    testq   %rdx, %rdx
    jle     .Lj_done
.Lj_tail_loop:
    vmovsd  (%r13), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vmovsd  (%rdi), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi)
    addq    $8, %r13
    addq    $8, %rdi
    decq    %rdx
    jnz     .Lj_tail_loop
.Lj_done:

    addq    %r11, %rsi                  /* next row */
    incq    %rcx
    cmpq    %r8, %rcx
    jl      .Li_loop

.Lnext_k:
    incq    %r12
    jmp     .Lk_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   lu, .-lu
    .section .note.GNU-stack,"",@progbits
