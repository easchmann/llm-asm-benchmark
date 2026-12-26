/* call-id: 713693 */
#
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V AMD64 entry: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Strategy (four queries per AVX2 chunk, branchless binary search):
#   For each chunk of 4 queries, run 4 independent binary searches as one
#   64-bit lane per query:  low = 0, high = n, and for k = floor(log2(n))+1
#   (= bsr(n)+1) iterations do
#       mid  = (low + high) >> 1
#       val  = sorted[min(mid, n-1)]          (clamped gather, see below)
#       mask = (key > val)
#       low  = mask ? mid+1 : low
#       high = mask ? high : mid
#   Each step shrinks high-low by at least half, so after bsr(n)+1 steps every
#   lane has low == high == the answer.
#
# Clamp note (this fixes an error in the plan): mid only exceeds n-1 when
# low == high == n, i.e. the lane has already converged upward (answer == n,
# which forces sorted[n-1] < key).  Without the clamp a later iteration would
# gather sorted[n] -- one qword past the end of the array -- and would write
# low = n+1.  Clamping the gather index (and the mid used in the updates) to
# n-1 keeps every access in bounds and leaves such a lane stable at n.
#
# All registers used are caller-saved; no callee-saved register is touched,
# no stack frame, no calls, no AVX-512.
#
        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        # ---- iteration count k = bsr(n) + 1  (n >= 1, so bsr is defined) ----
        bsr     %rdi, %r9               # r9 = k, kept for every chunk

        # ---- ymm10 = broadcast(n - 1)  (upper bound for the gather index) ----
        lea     -1(%rdi), %rax
        vmovq   %rax, %xmm11
        vbroadcastsd %xmm11, %ymm10

        # ---- ymm7 = broadcast(n) (kept live for the whole function) ----
        vmovq   %rdi, %xmm11
        vbroadcastsd %xmm11, %ymm7

        # ---- ymm8 = all ones (gather mask, every lane active) ----
        vpxor   %xmm8, %xmm8, %xmm8
        vpcmpeqq %ymm8, %ymm8, %ymm8

        # ---- ymm9 = broadcast(1) (for mid + 1) ----
        mov     $1, %eax
        vmovq   %rax, %xmm11
        vpbroadcastq %xmm11, %ymm9

        # ---- split q into 4-wide chunks and a 0..3 wide scalar tail ----
        mov     %rdx, %r11
        and     $3, %r11                # r11 = q & 3 (tail query count)
        shr     $2, %rdx                # rdx = q >> 2 (chunk count)
        test    %rdx, %rdx
        je      .Ltail

.Lchunk:
        vmovdqu (%rcx), %ymm0           # ymm0 = keys[t..t+3]
        vpxor   %xmm1, %xmm1, %xmm1     # ymm1 = low = 0
        vmovdqa %ymm7, %ymm2            # ymm2 = high = n
        mov     %r9, %rax               # inner iteration counter = k (k >= 1)

.Lsearch:
        vpaddq  %ymm1, %ymm2, %ymm3     # low + high   (no wrap: both <= n)
        vpsrlq  $1, %ymm3, %ymm3        # mid = (low + high) >> 1
        vpcmpgtq %ymm10, %ymm3, %ymm5   # mask = (mid > n-1)
        vpblendvb %ymm5, %ymm10, %ymm3, %ymm3   # mid = clamp(mid, n-1)
        vpgatherqq %ymm8, (%rsi,%ymm3,8), %ymm4 # ymm4 = sorted[mid]
        vpcmpgtq %ymm4, %ymm0, %ymm5    # mask = (key > sorted[mid])
        vpaddq  %ymm3, %ymm9, %ymm6     # mid + 1
        vpblendvb %ymm5, %ymm6, %ymm1, %ymm1    # low  = mask ? mid+1 : low
        vpblendvb %ymm5, %ymm2, %ymm3, %ymm2    # high = mask ? high  : mid
        dec     %rax
        jne     .Lsearch

        vmovdqu %ymm1, (%r8)            # low == high == answer, store 4 results
        add     $32, %rcx
        add     $32, %r8
        dec     %rdx
        jne     .Lchunk

.Ltail:
        test    %r11d, %r11d
        je      .Ldone
        mov     %r11d, %edx             # scalar loop counter (r9/k no longer needed)

.Ltail_q:
        mov     (%rcx), %rax            # key
        xor     %r10d, %r10d            # low = 0
        vmovq   %xmm7, %r9              # high = n (reload from the broadcast)

.Ltail_search:
        lea     (%r10,%r9), %r11
        shr     $1, %r11                # mid = (low + high) >> 1
        cmp     (%rsi,%r11,8), %rax     # flags = key - sorted[mid]
        lea     1(%r11), %rdi           # mid + 1 (lea does not touch flags)
        cmovg   %rdi, %r10              # sorted[mid] < key  -> low = mid+1
        cmovle  %r11, %r9               # sorted[mid] >= key -> high = mid
        cmp     %r10, %r9
        jg      .Ltail_search           # while (low < high)

        mov     %r10, (%r8)
        add     $8, %rcx
        add     $8, %r8
        dec     %edx
        jne     .Ltail_q

.Ldone:
        vzeroupper
        ret
        .size   lower_bound, .-lower_bound
