/* lower_bound -- x86-64 Linux / System V
 *
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 *   %rdi = n       (n >= 1)
 *   %rsi = sorted  (n qwords, non-decreasing)
 *   %rdx = q       (q >= 1)
 *   %rcx = keys    (q qwords)
 *   %r8  = idx     (q qwords, output)
 *
 * Idea:   idx[t] = number of elements of sorted[] that are < keys[t].
 *
 * For a small table scanned repeatedly this count is computed with AVX2
 * (4 queries at a time); everything else uses a branchless binary search.
 * No scratch registers other than %rax,%r9,%r10,%r11 are used, so no
 * prologue/epilogue are needed (and %rcx/%rdx/%r8 are never clobbered
 * in a way that breaks the outer query loop).
 */

        .text
        .p2align 4
        .globl  lower_bound
        .type   lower_bound, @function

lower_bound:
        /* only worth vectorizing a small table with many queries */
        cmpq    $128, %rdi
        ja      .Lscalar_check
        cmpq    $8, %rdx
        jb      .Lscalar_check

        /* ----------------------------------------------------------------
         * AVX2 path: for a batch of 4 queries accumulate
         *   acc[j] += 1  for every sorted[i] with sorted[i] < keys[t+j]
         * i.e. mask = vpcmpgtq(sorted[i], keys)  ->  acc -= mask
         * Only whole in-array words are read/written, so nothing can be
         * touched outside the buffers even at page boundaries.
         * ---------------------------------------------------------------- */
        .p2align 4
.Lvec_batch:
        vmovdqu (%rcx), %ymm1               /* 4 keys                       */
        vpxor   %ymm0, %ymm0, %ymm0         /* acc = 0                      */
        movq    %rsi, %r10                  /* walk over sorted             */
        movq    %rdi, %r11                  /* elements left                */

        .p2align 4
.Lvec_group:
        cmpq    $4, %r11
        jb      .Lvec_rest
        vmovdqu (%r10), %ymm2               /* 4 sorted elements            */
        vpcmpgtq %ymm2, %ymm1, %ymm3        /* keys > sorted[i] ? -1 : 0    */
        vpsubq  %ymm3, %ymm0, %ymm0         /* acc += 1 in true lanes       */
        addq    $32, %r10
        subq    $4, %r11
        jmp     .Lvec_group

        .p2align 4
.Lvec_rest:
        testq   %r11, %r11
        jz      .Lvec_store
.Lvec_tail:
        vpbroadcastq (%r10), %ymm2
        vpcmpgtq %ymm2, %ymm1, %ymm3
        vpsubq  %ymm3, %ymm0, %ymm0
        addq    $8, %r10
        decq    %r11
        jnz     .Lvec_tail

.Lvec_store:
        vmovdqu %ymm0, (%r8)                /* idx[t..t+3] = counts         */
        addq    $32, %rcx                   /* next 4 keys                  */
        addq    $32, %r8                    /* next 4 slots of idx          */
        subq    $4, %rdx                    /* queries left                 */
        cmpq    $4, %rdx
        jae     .Lvec_batch

        /* 0..3 queries left -> fall through to the scalar code */

        /* ----------------------------------------------------------------
         * Scalar path: branchless binary search over sorted[0..n).
         * Invariant lo <= hi, answer lies in [lo,hi); stops with lo == hi.
         * The key is reloaded from (%rcx) in the inner loop so that %rcx
         * (keys pointer) stays intact across the queries.
         * ---------------------------------------------------------------- */
        .p2align 4
.Lscalar_check:
        testq   %rdx, %rdx
        jz      .Ldone

        .p2align 4
.Lscalar_loop:
        xorq    %r9, %r9                    /* lo = 0                       */
        movq    %rdi, %r10                  /* hi = n                       */

        .p2align 4
.Liter:
        leaq    (%r9, %r10), %r11           /* lo + hi  (leaves flags)      */
        shrq    %r11                        /* mid = (lo + hi) / 2          */
        movq    (%rcx), %rax                /* key                          */
        cmpq    %rax, (%rsi, %r11, 8)       /* sorted[mid] ? key            */
        leaq    1(%r11), %rax               /* mid + 1  (leaves flags)      */
        cmovl   %rax, %r9                   /* sorted[mid] < key  -> lo=mid+1 */
        cmovge  %r11, %r10                  /* sorted[mid] >= key -> hi=mid   */
        cmpq    %r9, %r10
        ja      .Liter                      /* while (lo < hi)              */

        movq    %r9, (%r8)                  /* idx[t] = lo                  */
        addq    $8, %rcx                    /* next key                     */
        addq    $8, %r8                     /* next output slot             */
        decq    %rdx                        /* queries left                 */
        jnz     .Lscalar_loop

.Ldone:
        vzeroupper
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
