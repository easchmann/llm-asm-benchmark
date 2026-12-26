/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 *   idx[t] = min { i in [0,n] : i = n or sorted[i] >= keys[t] }
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Strategy:
 *   - keys are processed 4 at a time with an AVX2 vectorized binary search
 *     (each of the 4 lanes keeps its own [lo, hi) interval).
 *   - remaining keys (q % 4) use a scalar branchless binary search.
 *   - no external calls, no callee-saved registers are touched.
 *
 * Vector loop invariant:  0 <= lo <= hi <= n  and  lower bound of the key is in [lo,hi].
 * A lane where lo == hi is finished; such lanes are frozen and their probe index is
 * clamped to n-1 so that every load performed is in bounds.
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
        .p2align 6
lower_bound:
        /* rdi = n , rsi = sorted , rdx = q , rcx = keys , r8 = idx */
        subq    $72, %rsp                /* scratch: 0..31 mids, 32..63 values */

        movq    %rdx, %rdi               /* keys still to be processed */
        cmpq    $4, %rdi
        jb      .Ltail

        /* constants (kept for the whole loop) */
        vpcmpeqb %ymm8, %ymm8, %ymm8     /* ymm8 = all bits set */
        vpsrlq  $63, %ymm8, %ymm10       /* ymm10 = 1 in every qword lane */
        leaq    -1(%r8), %r10
        vpbroadcastq %r10, %ymm9         /* ymm9 = n - 1 in every lane */

        .p2align 5
.Lblock:
        vmovdqu  (%rcx), %ymm0           /* keys of this group of 4 */
        vpxor    %ymm1, %ymm1, %ymm1     /* lo = 0 */
        vpbroadcastq %r8, %ymm2          /* hi = n */

        /* ---- 4 lane branchless binary search ---- */
        .p2align 5
.Lvec:
        vpcmpeqq %ymm2, %ymm1, %ymm7     /* lanes that are finished: lo == hi */
        vpxor    %ymm8, %ymm7, %ymm6     /* active lanes */
        vptest   %ymm6, %ymm6
        jz       .Lvec_done

        /* mid = lo + ((hi - lo) >> 1), clamped to at most n-1 (stale lanes) */
        vpsubq   %ymm1, %ymm2, %ymm3     /* hi - lo */
        vpsrlq   $1, %ymm3, %ymm3        /* (hi - lo) >> 1 */
        vpaddq   %ymm1, %ymm3, %ymm3     /* mid */
        vpminsq  %ymm9, %ymm3, %ymm3     /* mid = min(mid, n-1) */

        /* gather sorted[mid] for the four lanes (index scattered, data longs) */
        vmovdqu  %ymm3, (%rsp)
        movq     0(%rsp), %r10
        movq     (%rsi,%r10,8), %r10
        movq     %r10, 32(%rsp)
        movq     8(%rsp), %r10
        movq     (%rsi,%r10,8), %r10
        movq     %r10, 40(%rsp)
        movq     16(%rsp), %r10
        movq     (%rsi,%r10,8), %r10
        movq     %r10, 48(%rsp)
        movq     24(%rsp), %r10
        movq     (%rsi,%r10,8), %r10
        movq     %r10, 56(%rsp)
        vmovdqu  32(%rsp), %ymm4          /* sorted[mid] for each lane */

        /* H = (val >= key)  <=>  min(key,val) == key */
        vpminsq  %ymm0, %ymm4, %ymm5      /* min(key, val) */
        vpcmpeqq %ymm0, %ymm5, %ymm5      /* H */

        /* E = active & H  (hi <- mid) ,  F = active & ~H  (lo <- mid+1) */
        vpand    %ymm6, %ymm5, %ymm11     /* E */
        vpxor    %ymm11, %ymm6, %ymm5     /* F = active ^ E */

        vpaddq   %ymm3, %ymm10, %ymm12    /* mid + 1 */

        /* hi = E ? mid : hi   implemented as  hi ^= E & (hi ^ mid) */
        vpxor    %ymm3, %ymm2, %ymm13
        vpand    %ymm11, %ymm13, %ymm13
        vpxor    %ymm13, %ymm2, %ymm2

        /* lo = F ? mid+1 : lo  implemented as  lo ^= F & (lo ^ (mid+1)) */
        vpxor    %ymm12, %ymm1, %ymm13
        vpand    %ymm5, %ymm13, %ymm13
        vpxor    %ymm13, %ymm1, %ymm1

        jmp      .Lvec

.Lvec_done:
        vmovdqu  %ymm1, (%rsp)            /* the four answers */
        movq     0(%rsp), %r10
        movq     %r10, 0(%r9)
        movq     8(%rsp), %r10
        movq     %r10, 8(%r9)
        movq     16(%rsp), %r10
        movq     %r10, 16(%r9)
        movq     24(%rsp), %r10
        movq     %r10, 24(%r9)

        addq     $32, %rcx
        addq     $32, %r9
        subq     $4, %rdi
        cmpq     $4, %rdi
        jae      .Lblock

        /* ---------------- tail: q % 4 keys ---------------- */
.Ltail:
        testq    %rdi, %rdi
        jz       .Lret

.Ltail_loop:
        xorl     %eax, %eax              /* lo = 0 */
        movq     %r8, %r11               /* hi = n */
        .p2align 4
.Lfind:
        cmpq     %r11, %rax              /* lo ? hi */
        jae      .Lstore                 /* lo >= hi : converged */
        movq     %r11, %r10
        subq     %rax, %r10              /* hi - lo */
        shrq     %r10                    /* (hi - lo) >> 1 */
        leaq     (%rax,%r10), %r10       /* mid = lo + ((hi - lo) >> 1) */
        movq     (%rsi,%r10,8), %rdx     /* val = sorted[mid] */
        cmpq     (%rcx), %rdx            /* val ? key  (flags = val - key) */
        leaq     1(%r10), %rdx           /* mid + 1 (lea keeps flags) */
        cmovl    %rdx, %rax              /* val < key  : lo = mid + 1 */
        cmovge   %r10, %r11              /* val >= key : hi = mid */
        jmp      .Lfind

.Lstore:
        movq     %rax, (%r9)             /* idx[t] = lo */
        addq     $8, %rcx
        addq     $8, %r9
        decq     %rdi
        jnz      .Ltail_loop

.Lret:
        addq     $72, %rsp
        ret
        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
