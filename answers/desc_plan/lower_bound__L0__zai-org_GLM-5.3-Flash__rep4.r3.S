# lower_bound -- vectorized (AVX2, 4 queries at a time) lower-bound binary search.
#
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V AMD64 args: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Queries are processed in batches of 4 (one ymm).  All four lanes advance
# one binary-search step per iteration in lockstep.  sorted[mid] is fetched
# with the AVX2 gather vpgatherdq, whose *dword* index lanes therefore need a
# packed 32-bit index vector (mid fits in 32 bits whenever n < 2^31; a fully
# scalar fallback handles larger n).  The gather mask doubles as the "active
# lane" mask, so finished lanes never load memory (and can never read past
# the end of `sorted`).  Remaining q mod 4 queries go through a scalar loop.

    .text
    .p2align 4
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    # r9  = q
    # r10 = keys + (q & ~3)*8  (end of the full batches)
    # r11 = keys + q*8         (end of all queries)
    movq    %rdx, %r9
    andq    $-4, %rdx
    leaq    (%rcx,%rdx,8), %r10
    leaq    (%rcx,%r9,8), %r11

    # ymm6 = vector of ones (constant, used for mid + 1 in the lo update)
    vpcmpeqq %ymm6, %ymm6, %ymm6
    vpsrlq  $63, %ymm6, %ymm6

    # vpgatherdq uses 32-bit indices; if n does not fit in a (positive) 32-bit
    # value, use the scalar path for every query.
    movq    %rdi, %rax
    shrq    $31, %rax
    jnz     .Lscalar_tail          # n >= 2^31  -> all-scalar fallback

    # no full batches at all -> scalar tail only
    cmpq    %r10, %rcx
    je      .Lscalar_tail

    # ------------------------------------------------------------------
    # Vector batch loop: 4 queries at a time, lockstep binary search.
    # ymm0 = lo, ymm1 = hi, ymm2 = keys, ymm3 = gathered sorted[mid],
    # ymm4 = active mask, ymm5 = mid, ymm6 = ones, ymm7 = cond/hi mask,
    # ymm8 = scratch for the packed dword gather indices.
    # ------------------------------------------------------------------
.Lbatch_loop:
    vmovdqu (%rcx), %ymm2              # keys[t..t+3] (unaligned load)
    vpxor   %ymm0, %ymm0, %ymm0        # lo = 0
    vmovq   %rdi, %xmm1
    vpbroadcastq %xmm1, %ymm1          # hi = n

.Linner_loop:
    # active = (hi > lo); exit inner loop when no lane is active
    vpcmpgtq %ymm0, %ymm1, %ymm4       # ymm4 = (ymm1 > ymm0) = (hi > lo)
    vptest  %ymm4, %ymm4
    je      .Lbatch_store

    # mid = lo + (hi - lo) / 2   (hi - lo >= 0, so logical shift is fine)
    vpsubq  %ymm0, %ymm1, %ymm7        # ymm7 = hi - lo
    vpsrlq  $1, %ymm7, %ymm7           # ymm7 = (hi - lo) / 2
    vpaddq  %ymm7, %ymm0, %ymm5        # ymm5 = mid (qword lanes)

    # Build the packed dword index vector that vpgatherdq needs:
    # xmm7 low half of ymm5 as dwords: [m0, 0, m1, 0]
    # xmm8 high half of ymm5 as dwords: [m2, 0, m3, 0]
    # then shuffle to [m0, m1, m2, m3]  (mid < 2^31 on this path)
    vmovdqa     %xmm5, %xmm7
    vextracti128 $1, %ymm5, %xmm8
    vpshufd     $0x88, %xmm7, %xmm7    # [m0, m1, m0, m1]
    vpshufd     $0x88, %xmm8, %xmm8    # [m2, m3, m2, m3]
    vpunpcklqdq %xmm8, %xmm7, %xmm8    # [m0, m1, m2, m3]

    # Gather sorted[mid] for active lanes only (gather mask = active).
    # Every active lane satisfies lo <= mid <= hi-1 <= n-1, so the load is
    # in bounds; finished lanes (lo == hi, possibly lo == n) never touch
    # memory -- their destination lanes are simply zeroed by the gather.
    vpgatherdq  %ymm4, (%rsi,%xmm8,8), %ymm3

    # cond = (sorted[mid] < key)  <=>  key > sorted[mid]
    vpcmpgtq %ymm3, %ymm2, %ymm7       # ymm7 = (ymm2 > ymm3)
    vpand    %ymm4, %ymm7, %ymm7       # restrict cond to active lanes

    # lo += ((mid + 1) - lo) & cond, i.e. lo = mid + 1 where cond
    vpaddq  %ymm6, %ymm5, %ymm3        # ymm3 = mid + 1
    vpsubq  %ymm0, %ymm3, %ymm3        # ymm3 = mid + 1 - lo
    vpand   %ymm7, %ymm3, %ymm3
    vpaddq  %ymm3, %ymm0, %ymm0        # lo += ...

    # hi += (mid - hi) & (active ^ cond), i.e. hi = mid where active & !cond.
    # Inactive lanes keep lo == hi (they can never become active again).
    vpxor   %ymm4, %ymm7, %ymm7        # ymm7 = active ^ cond = active & ~cond
    vpsubq  %ymm1, %ymm5, %ymm3        # ymm3 = mid - hi
    vpand   %ymm7, %ymm3, %ymm3
    vpaddq  %ymm3, %ymm1, %ymm1        # hi += ...

    jmp     .Linner_loop

.Lbatch_store:
    vmovdqu %ymm0, (%r8)               # store the 4 results (full batch only)
    addq    $32, %rcx
    addq    $32, %r8
    cmpq    %r10, %rcx
    jne     .Lbatch_loop

    # ------------------------------------------------------------------
    # Scalar tail: q mod 4 remaining queries (also covers q < 4 and the
    # all-scalar fallback).  r9 = key, r10 = lo, rdx = hi, rax = mid.
    # ------------------------------------------------------------------
.Lscalar_tail:
    cmpq    %r11, %rcx
    je      .Ldone
.Ltail_loop:
    movq    (%rcx), %r9                # key
    xorl    %r10d, %r10d               # lo = 0
    movq    %rdi, %rdx                 # hi = n
.Ltail_search:
    cmpq    %rdx, %r10                 # lo < hi ?
    jge     .Ltail_store
    movq    %rdx, %rax
    subq    %r10, %rax                 # hi - lo
    shrq    $1, %rax
    addq    %r10, %rax                 # mid = lo + (hi - lo) / 2
    cmpq    %r9, (%rsi,%rax,8)         # sorted[mid] < key ? (signed)
    jl      .Ltail_lo
    movq    %rax, %rdx                 # hi = mid
    jmp     .Ltail_search
.Ltail_lo:
    leaq    1(%rax), %r10              # lo = mid + 1
    jmp     .Ltail_search
.Ltail_store:
    movq    %r10, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    cmpq    %r11, %rcx
    jne     .Ltail_loop

.Ldone:
    vzeroupper
    ret
.size lower_bound, .-lower_bound
