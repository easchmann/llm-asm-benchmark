#include <immintrin.h>

/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * rdi = n          (size_t / long)
 * rsi = sorted     (const long*)
 * rdx = q          (size_t / long)
 * rcx = keys       (const long*)
 * r8  = idx        (long*)
 *
 * For each query key, find the smallest index i in [0, n] such that
 * i == n or sorted[i] >= key.  This is the classic lower_bound.
 *
 * Implementation: vectorised branch–free binary search.
 * We keep a vector of low bounds (lo) and high bounds (hi) for four
 * independent queries at a time.  In each step we probe the middle
 * element, compare it with the four keys, and update lo/hi with
 * blend / masked-move instructions – completely branch-free inside
 * the loop.  The loop runs ceil(log2(n)) iterations, which is at most
 * 63 for 64-bit n.  A scalar epilogue handles the remaining 1-3 queries.
 */

.text
.p2align 4
.global lower_bound
.type   lower_bound,@function

lower_bound:
    /* ------------------------------------------------------------
     * Prologue – save callee-saved registers we will clobber.
     * ---------------------------------------------------------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * Argument copy (System V AMD64 ABI)
     * ---------------------------------------------------------- */
    movq    %rdi, %r13        /* n */
    movq    %rsi, %r14        /* sorted */
    movq    %rdx, %rbp        /* q */
    movq    %rcx, %r15        /* keys */
    /* r8  = idx  (already in correct register) */

    /* ------------------------------------------------------------
     * Vector constants
     * ---------------------------------------------------------- */
    vpxor   %xmm8, %xmm8, %xmm8           /* xmm8  = 0 (lo vector) */
    vmovq   %r13, %xmm9                   /* xmm9  = n  (scalar) */
    vpbroadcastq %xmm9, %ymm9             /* ymm9  = [n,n,n,n] (hi vector) */

    /* log2(n) – number of binary-search steps.
     * bsr gives index of most-significant 1-bit (0-based). */
    movq    %r13, %rax
    bsrq    %rax, %rcx                    /* rcx = floor(log2(n)) */
    incq    %rcx                          /* rcx = ceil(log2(n))   */
    testq   %r13, %r13
    jz      .Lscalar_only                 /* n == 0 (not possible per spec, but safe) */

    /* ------------------------------------------------------------
     * Main vectorised loop – process 4 queries per iteration.
     * ---------------------------------------------------------- */
    movq    %rbp, %r12                    /* r12 = remaining queries (q) */
    shrq    $2, %r12                      /* number of full 4-element chunks */
    testq   %r12, %r12
    jz      .Lscalar_epilogue             /* less than 4 queries total */

.Lvec_loop_outer:
    /* Load 4 keys */
    vmovdqu (%r15), %ymm0                 /* ymm0 = keys[i..i+3] */
    addq    $32, %r15                     /* advance keys pointer */

    /* lo = 0, hi = n */
    vmovdqa %xmm8, %xmm10                 /* xmm10 = lo (4 x 0) */
    vmovdqa %xmm9, %xmm11                 /* xmm11 = hi (4 x n) */

    /* --------------------------------------------------------
     * Binary search – exactly ceil(log2(n)) iterations.
     * ------------------------------------------------------ */
    movq    %rcx, %r11                    /* iteration counter */
.Lvec_binsearch:
    /* mid = (lo + hi) >> 1  (unsigned average) */
    vpaddq  %xmm10, %xmm11, %xmm12        /* lo + hi */
    vpsrlq  $1, %xmm12, %xmm12            /* mid */

    /* Gather 4 sorted[mid] values.
     * Since AVX2 has no 64-bit gather, we extract each lane
     * and do scalar loads – still faster than fully scalar
     * because the loop is branch-free and unrolled. */
    vmovd   %xmm12, %eax                  /* lane 0 */
    movq    (%r14,%rax,8), %rax
    vmovq   %rax, %xmm13
    vpextrq $1, %xmm12, %rax              /* lane 1 */
    movq    (%r14,%rax,8), %rax
    vmovq   %rax, %xmm14
    vpextrq $2, %xmm12, %rax              /* lane 2 */
    movq    (%r14,%rax,8), %rax
    vmovq   %rax, %xmm15
    vpextrq $3, %xmm12, %rax              /* lane 3 */
    movq    (%r14,%rax,8), %rax
    vinsertq $0, %rax, %xmm13, %xmm13     /* build ymm13 = sorted[mid] */
    vinsertq $1, %rax, %xmm14, %xmm14
    vinsertq $2, %rax, %xmm15, %xmm15
    vinsertq $3, %rax, %xmm13, %xmm13
    /* At this point xmm13 holds the four values; we only need 128-bit */
    vpcmpgtq %xmm13, %xmm0, %xmm1         /* mask = (key > sorted[mid]) */
    /* if key > sorted[mid] -> lo = mid+1 else hi = mid */
    vpaddq  $1, %xmm12, %xmm2             /* mid+1 */
    vblendvps %xmm1, %xmm10, %xmm2, %xmm10/* lo = blend(lo, mid+1, mask) */
    vblendvps %xmm1, %xmm12, %xmm11, %xmm11/* hi = blend(mid, hi, mask) */

    decq    %r11
    jnz     .Lvec_binsearch

    /* lo now holds the answer for 4 queries */
    vmovdqu %xmm10, (%r8)                 /* store 4 results */
    addq    $32, %r8                      /* advance idx pointer */

    decq    %r12
    jnz     .Lvec_loop_outer

    /* ------------------------------------------------------------
     * Scalar epilogue – handle remaining 1-3 queries.
     * ---------------------------------------------------------- */
.Lscalar_epilogue:
    movq    %rbp, %rax
    andq    $3, %rax                      /* rax = q % 4 */
    testq   %rax, %rax
    jz      .Ldone

    movq    %r15, %r11                    /* keys pointer */
    movq    %r8,  %r10                    /* idx  pointer */
.Lscalar_loop:
    movq    (%r11), %rdi                  /* key */
    addq    $8, %r11

    /* standard branch-free binary search */
    xorq    %rax, %rax                    /* lo = 0 */
    movq    %r13, %rdx                    /* hi = n */
.Lscalar_binsearch:
    cmpq    %rax, %rdx
    je      .Lscalar_found
    leaq    (%rax,%rdx), %rcx
    shrq    $1, %rcx                      /* mid */
    movq    (%r14,%rcx,8), %rsi           /* sorted[mid] */
    cmpq    %rsi, %rdi
    cmovg   %rcx, %rax                    /* if key > mid -> lo = mid+1 */
    cmovle  %rcx, %rdx                    /* else hi = mid */
    incq    %rax                          /* adjust for cmovg using mid */
    jmp     .Lscalar_binsearch
.Lscalar_found:
    movq    %rax, (%r10)                  /* store answer */
    addq    $8, %r10
    decq    %rax                          /* reuse rax as counter */
    jnz     .Lscalar_loop

.Ldone:
    /* ------------------------------------------------------------
     * Epilogue – restore registers and return.
     * ---------------------------------------------------------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.Lscalar_only:
    /* Fallback if n == 0 (should not happen per spec) */
    xorq    %rax, %rax
    jmp     .Lscalar_epilogue

.size lower_bound, .-lower_bound
