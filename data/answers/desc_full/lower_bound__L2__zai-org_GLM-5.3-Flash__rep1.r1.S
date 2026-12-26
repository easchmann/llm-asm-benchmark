/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 *   idx[t] = min { i in [0,n] : i == n or sorted[i] >= keys[t] }
 *
 * Vectorized binary search (Shar's branchless formulation), 4 queries at a
 * time with per-lane gathers (VEX.128 4-lane gathers):
 *
 *   lo = 0; rem = n;
 *   while (rem > 1) {
 *       half = rem >> 1;  rem -= half;          // schedule is identical for
 *       mid = lo + (half - 1);                  // all queries (depends only
 *       if (sorted[mid] < key) lo += half;      // on n)
 *   }
 *   idx = lo + (sorted[lo] < key);
 *
 * Invariant guaranteed by the formulation: lo + rem <= n on entry to every
 * iteration, hence every gathered index (lo + half - 1, and the final lo)
 * satisfies 0 <= idx < n  =>  no out-of-bounds gather, no masks needed.
 * All vector work uses VEX.128 (xmm) instructions only; the last
 * (q % 4) queries are finished with a scalar binary search.
 */
    .text
    .globl  lower_bound
    .type   lower_bound, @function
    .p2align 4
lower_bound:
    /* args: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp                  /* (%rsp): bcast half-1, 8(%rsp): bcast half */

    movq    %rsi, %r12                 /* r12 = sorted (gather base) */
    movq    %rdx, %rbx                 /* rbx = q                    */
    movq    %rcx, %r13                 /* r13 = keys pointer         */
    movq    %r8,  %r14                 /* r14 = idx pointer          */
    movq    %rdi, %r15                 /* r15 = n                    */

    movq    %rbx, %rdx
    shrq    $2, %rdx                   /* number of full 4-lane blocks */
    testq   %rdx, %rdx
    je      .Lscalar_tail

.Lbatch:
    vmovdqu  (%r13), %xmm0             /* xmm0 = keys for the 4 lanes */
    vpxor    %xmm1, %xmm1, %xmm1       /* xmm1 = lo = 0               */
    movq     %r15, %r10                /* r10 = rem = n               */

.Lvsearch:
    cmpq    $1, %r10
    jle     .Lvf
    movq    %r10, %rax
    shrq    $1, %rax                   /* rax = half = rem >> 1       */
    subq    %rax, %r10                 /* rem -= half                 */
    leaq    -1(%rax), %r9              /* r9  = half - 1              */
    movq    %r9, (%rsp)
    vpbroadcastq (%rsp), %xmm3
    vpaddq  %xmm3, %xmm1, %xmm2        /* xmm2 = mid = lo + (half-1)  */
    vpcmpeqq %xmm5, %xmm5, %xmm5       /* xmm5 = all-ones gather mask */
    vpgatherqq %xmm5, (%r12,%xmm2,8), %xmm8   /* xmm8 = sorted[mid]   */
    vpcmpgtq %xmm8, %xmm0, %xmm7       /* xmm7 = (key > sval) ? ~0 : 0 */
    movq    %rax, 8(%rsp)
    vpbroadcastq 8(%rsp), %xmm4        /* xmm4 = half                 */
    vpand   %xmm7, %xmm4, %xmm4        /* (sval < key) ? half : 0     */
    vpaddq  %xmm4, %xmm1, %xmm1        /* lo += ...                   */
    jmp     .Lvsearch

.Lvf:
    vpcmpeqq %xmm5, %xmm5, %xmm5       /* xmm5 = all-ones gather mask */
    vpgatherqq %xmm5, (%r12,%xmm1,8), %xmm8   /* xmm8 = sorted[lo]    */
    vpcmpgtq %xmm8, %xmm0, %xmm7       /* xmm7 = (key > sval) ? ~0 : 0 */
    vpsrlq  $63, %xmm7, %xmm7          /* 1 where sorted[lo] < key    */
    vpaddq  %xmm7, %xmm1, %xmm1        /* idx = lo + (sorted[lo]<key) */
    vmovdqu %xmm1, (%r14)
    addq    $32, %r13
    addq    $32, %r14
    decq    %rdx
    jne     .Lbatch

.Lscalar_tail:
    andq    $3, %rbx                   /* q % 4 remaining queries */
    jz      .Ldone
.Lscalar_loop:
    movq    (%r13), %rax               /* key = keys[t]           */
    xorl    %r10d, %r10d               /* lo = 0                  */
    movq    %r15, %r11                 /* rem = n                 */
.Ls_search:
    cmpq    $1, %r11
    jle     .Ls_fin
    movq    %r11, %r9
    shrq    $1, %r9                    /* r9 = half               */
    subq    %r9, %r11                  /* rem -= half             */
    leaq    -1(%r10,%r9,1), %rdx       /* mid = lo + half - 1     */
    cmpq    %rax, (%r12,%rdx,8)        /* flags = sorted[mid] - key */
    jge     .Ls_skip
    addq    %r9, %r10                  /* lo += half              */
.Ls_skip:
    jmp     .Ls_search
.Ls_fin:
    cmpq    %rax, (%r12,%r10,8)        /* flags = sorted[lo] - key  */
    jge     1f
    incq    %r10                       /* idx = lo + (sorted[lo]<key) */
1:  movq    %r10, (%r14)
    addq    $8, %r13
    addq    $8, %r14
    decq    %rbx
    jne     .Lscalar_loop

.Ldone:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
