/* lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each t in 0..q-1:
 *      idx[t] = min { i in 0..n : i == n || sorted[i] >= keys[t] }
 *
 * System V AMD64 ABI:  rdi=n  rsi=sorted  rdx=q  rcx=keys  r8=idx   (void return)
 *
 * Algorithm
 * ---------
 * `sorted` is non-decreasing and every comparison is SIGNED.
 *
 * The array is split into nb = n>>2 complete blocks of 4 elements.
 * For a block b, `sorted[4*b + 3]` is the largest element of the block, so
 *      R(b) := "the whole block b is below the key"
 *           <=>  sorted[4*b + 3] < key
 * is monotone in b.  A branchless binary search over b in [0, nb] finds
 *      b* = first block with !R(b), or nb if every complete block is below.
 * Then:
 *   - if b* < nb : the answer is 4*b* + j, where j is the first lane of
 *     block b* with sorted[4*b* + j] >= key  (one AVX2 compare).
 *   - if b* == nb: all complete blocks are below the key, and the remaining
 *     elements (indices n-r .. n-1, r = n mod 4 <= 3) all lie inside the
 *     last four elements of the array, i.e. elements n-4 .. n-1.  The same
 *     AVX2 4-lane selection over that window gives (n-4)+j or n.
 *     (This path is only reached when nb >= 1, i.e. n >= 4, so the window
 *      is inside the array.)
 *   - n = 1,2,3 (nb == 0): plain scalar scan.
 *
 * Per query: O(log n) work; vectors are used only for the final 4 lanes.
 * AVX2 only (vpcmpgtq / vpbroadcastq / vmovdqu / vmovmskpd).  No AVX-512.
 * No calls to any other function.
 */

        .text
        .p2align 4

        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        pushq   %rbx                    /* rbx = current key (callee saved)  */
        pushq   %r12                    /* r12 = nb = n >> 2                 */

        /* ---------- small n (n = 1,2,3) : scalar path ---------- */
        cmpq    $4, %rdi
        jl      .Lsmall_n

        /* ---------- n >= 4 : prepare the block count ---------- */
        movq    %rdi, %r12
        shrq    $2, %r12                /* r12 = nb = n >> 2 (logical)       */

        testq   %rdx, %rdx              /* q == 0 -> nothing to do           */
        jz      .Lreturn

        .p2align 4
/* ------------------------- query loop ------------------------- */
.Lquery:
        movq    (%rcx), %rbx            /* rbx = keys[t]                     */

        /* branchless binary search on block index b in [0, nb]  */
        xorl    %r9d, %r9d              /* lo = 0                            */
        movq    %r12, %r10              /* hi = nb                           */

        .p2align 4
.Lbinsearch:
        cmpq    %r10, %r9               /* lo >= hi ?  -> done               */
        jge     .Lbinsearch_done
        leaq    (%r9,%r10), %rax
        shrq    $1, %rax                /* mid = (lo+hi) >> 1                */
        leaq    (,%rax,4), %r11         /* r11 = 4*mid                       */
        movq    24(%rsi,%r11,8), %r11   /* sorted[4*mid + 3]  (byte off 24)  */
        cmpq    %rbx, %r11              /* sorted[..] - key  (signed)        */
        leaq    1(%rax), %r11           /* mid+1 (does not touch flags)      */
        cmovl   %r11, %r9               /* val < key -> lo  = mid+1          */
        cmovge  %rax, %r10              /* else      -> hi  = mid            */
        jmp     .Lbinsearch

.Lbinsearch_done:
        /* r9 = b* = first block not completely below the key (or nb) */
        cmpq    %r12, %r9
        je      .Ltail_window

        /* ---- b* < nb : resolve block b* with one AVX2 compare ---- */
        vmovq   %rbx, %xmm0
        vpbroadcastq %xmm0, %ymm0       /* key in all four 64-bit lanes      */
        shlq    $2, %r9                 /* base element = 4*b*               */
        leaq    (%rsi,%r9,8), %r11      /* &sorted[4*b*]  (32-byte block)    */
        jmp     .Lresolve

        .p2align 4
.Ltail_window:
        /* ---- all complete blocks below the key: last 4 elements ---- */
        vmovq   %rbx, %xmm0
        vpbroadcastq %xmm0, %ymm0
        leaq    -4(%rdi), %r9           /* base element = n - 4              */
        leaq    (%rsi,%r9,8), %r11      /* &sorted[n-4]  (ends exactly at
                                           the end of the array)            */

        /* ---- shared 4-lane resolution ---- */
.Lresolve:
        vmovdqu (%r11), %ymm1           /* four longs of `sorted`            */
        vpcmpgtq %ymm1, %ymm0, %ymm2    /* lane = -1 <=> key > sorted[i]     */
        vmovmskpd %ymm2, %eax           /* bit j = 1 <=> sorted[base+j] < key*/
        notl    %eax
        andl    $0xF, %eax              /* bit j = 1 <=> sorted[base+j] >=key*/
        jz      .Lstore_n               /* no lane qualifies -> answer n     */
        bsfl    %eax, %eax              /* j = first qualifying lane         */
        addq    %r9, %rax               /* answer = base + j                 */
        movq    %rax, (%r8)
        jmp     .Ladvance

.Lstore_n:
        movq    %rdi, (%r8)             /* answer = n                        */

.Ladvance:
        addq    $8, %rcx                /* next key    (stride 8 bytes)      */
        addq    $8, %r8                 /* next slot in idx                  */
        decq    %rdx                    /* one query done                    */
        jnz     .Lquery
        jmp     .Lreturn

        .p2align 4
/* ---------------- n = 1,2,3 : scalar lower bound ---------------- */
.Lsmall_n:
        testq   %rdx, %rdx
        jz      .Lreturn

.Lsmall_query:
        movq    (%rcx), %rbx            /* key = keys[t]                     */
        xorl    %r9d, %r9d              /* j = 0                             */
.Lsmall_scan:
        cmpq    %rdi, %r9               /* j >= n ?                          */
        jge     .Lsmall_nfound
        cmpq    %rbx, (%rsi,%r9,8)      /* sorted[j] - key  (signed)         */
        jge     .Lsmall_found           /* sorted[j] >= key                  */
        incq    %r9
        jmp     .Lsmall_scan
.Lsmall_nfound:
        movq    %rdi, %r9               /* no element >= key -> n            */
.Lsmall_found:
        movq    %r9, (%r8)
        addq    $8, %rcx
        addq    $8, %r8
        decq    %rdx
        jnz     .Lsmall_query

        /* --------------------- end of function --------------------- */
.Lreturn:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
