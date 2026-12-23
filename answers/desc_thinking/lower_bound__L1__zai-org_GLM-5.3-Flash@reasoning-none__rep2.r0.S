/* lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each query t:  idx[t] = min { i in [0..n] : i == n or sorted[i] >= keys[t] }
 *
 * Algorithm: branchless binary search; the length sequence
 *     len: n -> n - n/2 -> ... -> 1
 * is independent of the searched key, so 4 queries are searched
 * simultaneously with AVX2 gathers (one shared iteration count):
 *
 *     base = 0, len = n
 *     while (len > 1) {
 *         half = len >> 1
 *         base += (sorted[base+half-1] < key) ? half : 0
 *         len  -= half
 *     }
 *     idx = base + (sorted[base] < key)
 *
 * Invariant: answer - base in [0, len]  =>  base + len <= n.  Hence the
 * probe index base+half-1 (half <= len) and the final probe base are always
 * < n: every access is in bounds, including lanes of the final partial
 * group (their dummy results are simply discarded, and they never fetch or
 * store outside the arrays).
 *
 * The gather is issued with two identical all-ones registers covering the
 * mask/merge-source and destination roles (the register order of gathers
 * differs between syntaxes; reading both all-ones registers and ANDing
 * them afterwards yields the gathered data under either convention).
 */
        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 5
lower_bound:
        /* SysV args: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
        movq    %rdx, %r9               /* r9 = tail = q % 4 (0..3) */
        andq    $3, %r9
        leaq    3(%rdx), %rax
        shrq    $2, %rax                /* total groups = (q + 3) / 4 */
        movq    %rax, %rdx              /* rdx = groups remaining */
        testq   %rdx, %rdx
        je      .Ldone
        vpcmpeqd %ymm6, %ymm6, %ymm6
        vpsrlq  $63, %ymm6, %ymm6       /* ymm6 = {1,1,1,1} for the final += 1 */

                .p2align 4
.Lgroup_loop:
        cmpq    $1, %rdx
        jne     .Lfull_load
        testq   %r9, %r9
        jne     .Lpartial_load          /* final group holds only tail keys */
.Lfull_load:                            /* ymm0 = keys[4k .. 4k+3] */
        vmovdqu (%rcx), %ymm0
        addq    $32, %rcx
.Lsearch:
        vpxor   %ymm1, %ymm1, %ymm1     /* ymm1 = base = 0 (4 lanes) */
        movq    %rdi, %r10              /* r10 = len = n */
        cmpq    $1, %r10
        jbe     .Lvexit                 /* n == 1 -> only the final probe */

                .p2align 4
.Lvsearch:                              /* while (len > 1) */
        movq    %r10, %r11
        shrq    $1, %r11                /* r11 = half = len >> 1 */
        vmovq   %r11, %xmm2
        vpbroadcastq %xmm2, %ymm3       /* ymm3 = {half,half,half,half} */
        vpcmpeqd %ymm7, %ymm7, %ymm7    /* all-ones (gather mask role) */
        vpcmpeqd %ymm5, %ymm5, %ymm5    /* all-ones (gather dest role) */
        vpaddq  %ymm1, %ymm3, %ymm4     /* index lanes = base + half */
        vpgatherqq %ymm7, -8(%rsi,%ymm4,8), %ymm5 /* lanes: sorted[base+half-1] */
        vpand   %ymm7, %ymm5, %ymm2     /* ymm2 = gathered values */
        vpcmpgtq %ymm2, %ymm0, %ymm2    /* keys > arr  <=>  arr < key */
        vpand   %ymm3, %ymm2, %ymm2     /* keep half where arr < key */
        vpaddq  %ymm2, %ymm1, %ymm1     /* base += (arr < key) ? half : 0 */
        subq    %r11, %r10              /* len -= half */
        cmpq    $1, %r10
        ja      .Lvsearch

.Lvexit:                                /* len == 1 */
        vpcmpeqd %ymm7, %ymm7, %ymm7
        vpcmpeqd %ymm5, %ymm5, %ymm5
        vpgatherqq %ymm7, (%rsi,%ymm1,8), %ymm5    /* lanes: sorted[base] */
        vpand   %ymm7, %ymm5, %ymm2
        vpcmpgtq %ymm2, %ymm0, %ymm2    /* key > arr[base] */
        vpand   %ymm6, %ymm2, %ymm2
        vpaddq  %ymm2, %ymm1, %ymm1     /* result = base + (arr[base] < key) */

        cmpq    $1, %rdx
        jne     .Lstore_full
        testq   %r9, %r9
        je      .Lstore_full
        /* final partial group: store only the %r9 valid lanes */
        vmovdqu %ymm1, -32(%rsp)        /* spill result (red zone; leaf fn) */
        movq    -32(%rsp), %rax
        movq    %rax, (%r8)
        cmpq    $2, %r9
        jb      .Lps1
        movq    -24(%rsp), %rax
        movq    %rax, 8(%r8)
        je      .Lps1
        movq    -16(%rsp), %rax
        movq    %rax, 16(%r8)
.Lps1:
        leaq    (%r8,%r9,8), %r8        /* advance output by tail * 8 */
        decq    %rdx
        jnz     .Lgroup_loop
.Ldone:
        ret

                .p2align 4
.Lstore_full:
        vmovdqu %ymm1, (%r8)
        addq    $32, %r8
        decq    %rdx
        jnz     .Lgroup_loop
        ret

                .p2align 4
.Lpartial_load:                         /* tail = 1..3 keys remain */
        cmpq    $2, %r9
        jb      .Lpk1
        vmovdqu (%rcx), %xmm0           /* ymm0 = {k0, k1, 0, 0} */
        leaq    16(%rcx), %rcx
        je      .Lsearch                /* tail == 2 done (flags from cmp) */
        vmovq   (%rcx), %xmm1           /* tail == 3: xmm1 = {k2, 0} */
        vinserti128 $1, %xmm1, %ymm0, %ymm0   /* ymm0 = {k0, k1, k2, 0} */
        addq    $8, %rcx
        jmp     .Lsearch
.Lpk1:
        vmovq   (%rcx), %xmm0           /* ymm0 = {k0, 0, 0, 0} */
        addq    $8, %rcx
        jmp     .Lsearch

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
