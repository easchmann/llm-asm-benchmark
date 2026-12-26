/*
 * lower_bound.S
 *
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx);
 *
 * System V AMD64:  rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For each query t it computes
 *     idx[t] = min { i in [0,n] : i == n || sorted[i] >= keys[t] }
 * which for a non-decreasing array equals the number of elements that
 * are strictly less than keys[t].
 *
 * Strategy:
 *   - Queries are processed 6 at a time. All six binary searches are run
 *     in interleave over the same index partition (the step length only
 *     depends on n), so the six searches share every loop-control step.
 *   - Each per-query search is fully branchless (cmp/lea/cmov):
 *         invariant: answer in [lo, lo+len]
 *         while len > 1:
 *             half = len/2; len -= half;
 *             if (sorted[lo + half - 1] < key) lo += half;
 *         if (sorted[lo] < key) lo++;
 *   - The leftover q % 6 queries (and q < 6 entirely) are handled by a
 *     simple scalar loop.
 *
 * No external calls, no AVX-512; only plain x86-64 integer code.
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4
lower_bound:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rdi                 /* [rsp] = n (kept on stack) */

    cmpq    $6, %rdx
    jb      .Lscalar_init        /* q < 6: everything scalar */

    movq    %rdx, %rax
    cqto
    movq    $6, %r9
    idivq   %r9                  /* rax = q/6 (>=1), rdx = q%6 (0..5) */
    movq    %rax, %r15           /* number of 6-wide batches */
    jmp     .Lsingle             /* handle leftover queries first */

.Lscalar_init:
    xorl    %r15d, %r15d         /* no batch phase afterwards; rdx = q */

/* ---- scalar loop: process rdx queries, one at a time ---- */
.Lsingle:
    testq   %rdx, %rdx
    jz      .Lsingle_done
    movq    (%rcx), %r10         /* key */
    xorl    %r9d, %r9d           /* lo = 0 */
    movq    (%rsp), %r13         /* hi = n */
.Ls_loop:
    cmpq    %r13, %r9            /* lo vs hi (unsigned) */
    jae     .Ls_done
    leaq    (%r9,%r13), %rbp
    shrq    %rbp                 /* mid = (lo+hi)/2 */
    cmpq    %r10, (%rsi,%rbp,8)  /* sorted[mid] - key */
    jge     .Ls_hi               /* sorted[mid] >= key -> hi = mid */
    leaq    1(%rbp), %r9         /* lo = mid+1 */
    jmp     .Ls_loop
.Ls_hi:
    movq    %rbp, %r13
    jmp     .Ls_loop
.Ls_done:
    movq    %r9, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jmp     .Lsingle
.Lsingle_done:
    testq   %r15, %r15
    jz      .Lepi

/* ================= batch phase: 6 interleaved branchless searches =================
 * lanes: q0->r9, q1->r10, q2->r11, q3->r12, q4->rdx, q5->rdi
 * r13 = len (shared), rax = half, r14 = sorted + (half-1) */
.Lbatch:
    xorl    %r9d,  %r9d          /* lo_i = 0 */
    xorl    %r10d, %r10d
    xorl    %r11d, %r11d
    xorl    %r12d, %r12d
    xorl    %edx,  %edx
    xorl    %edi,  %edi
    movq    (%rsp), %r13         /* len = n */
.Lbin:
    cmpq    $1, %r13
    jle     .Lfin
    movq    %r13, %rax
    shrq    %rax                 /* half = len/2 */
    subq    %rax, %r13           /* len -= half */
    leaq    -8(%rsi,%rax,8), %r14 /* r14 = sorted + (half-1) */

    /* lane 0 */
    movq    (%rcx), %rbx
    movq    (%r14,%r9,8), %rbp   /* sorted[lo0 + half - 1] */
    cmpq    %rbp, %rbx           /* key - probed value */
    leaq    (%r9,%rax), %rbp
    cmovg   %rbp, %r9            /* lo0 += half if probe < key */

    /* lane 1 */
    movq    8(%rcx), %rbx
    movq    (%r14,%r10,8), %rbp
    cmpq    %rbp, %rbx
    leaq    (%r10,%rax), %rbp
    cmovg   %rbp, %r10

    /* lane 2 */
    movq    16(%rcx), %rbx
    movq    (%r14,%r11,8), %rbp
    cmpq    %rbp, %rbx
    leaq    (%r11,%rax), %rbp
    cmovg   %rbp, %r11

    /* lane 3 */
    movq    24(%rcx), %rbx
    movq    (%r14,%r12,8), %rbp
    cmpq    %rbp, %rbx
    leaq    (%r12,%rax), %rbp
    cmovg   %rbp, %r12

    /* lane 4 */
    movq    32(%rcx), %rbx
    movq    (%r14,%rdx,8), %rbp
    cmpq    %rbp, %rbx
    leaq    (%rdx,%rax), %rbp
    cmovg   %rbp, %rdx

    /* lane 5 */
    movq    40(%rcx), %rbx
    movq    (%r14,%rdi,8), %rbp
    cmpq    %rbp, %rbx
    leaq    (%rdi,%rax), %rbp
    cmovg   %rbp, %rdi

    cmpq    $1, %r13
    ja      .Lbin

/* ---- final 1-element step and result stores ---- */
.Lfin:
    /* lane 0 */
    movq    (%rcx), %rbx
    movq    (%rsi,%r9,8), %rbp   /* sorted[lo0] */
    cmpq    %rbp, %rbx
    leaq    1(%r9), %rbp
    cmovg   %rbp, %r9            /* lo0 += 1 if sorted[lo0] < key */
    movq    %r9, (%r8)

    /* lane 1 */
    movq    8(%rcx), %rbx
    movq    (%rsi,%r10,8), %rbp
    cmpq    %rbp, %rbx
    leaq    1(%r10), %rbp
    cmovg   %rbp, %r10
    movq    %r10, 8(%r8)

    /* lane 2 */
    movq    16(%rcx), %rbx
    movq    (%rsi,%r11,8), %rbp
    cmpq    %rbp, %rbx
    leaq    1(%r11), %rbp
    cmovg   %rbp, %r11
    movq    %r11, 16(%r8)

    /* lane 3 */
    movq    24(%rcx), %rbx
    movq    (%rsi,%r12,8), %rbp
    cmpq    %rbp, %rbx
    leaq    1(%r12), %rbp
    cmovg   %rbp, %r12
    movq    %r12, 24(%r8)

    /* lane 4 */
    movq    32(%rcx), %rbx
    movq    (%rsi,%rdx,8), %rbp
    cmpq    %rbp, %rbx
    leaq    1(%rdx), %rbp
    cmovg   %rbp, %rdx
    movq    %rdx, 32(%r8)

    /* lane 5 */
    movq    40(%rcx), %rbx
    movq    (%rsi,%rdi,8), %rbp
    cmpq    %rbp, %rbx
    leaq    1(%rdi), %rbp
    cmovg   %rbp, %rdi
    movq    %rdi, 40(%r8)

    addq    $48, %rcx
    addq    $48, %r8
    decq    %r15
    jnz     .Lbatch

.Lepi:
    popq    %rdi
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   lower_bound, .-lower_bound
