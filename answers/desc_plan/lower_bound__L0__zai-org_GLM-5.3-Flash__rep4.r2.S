# lower_bound - vectorized (4 queries per batch) lower-bound binary search, AVX2.
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# System V AMD64: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

    .text
    .p2align 4
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    # r9  = q
    # r10 = keys + (q & ~3) * 8   (end of full batches)
    # r11 = keys + q * 8          (end of all queries)
    movq    %rdx, %r9
    andq    $-4, %rdx
    leaq    (%rcx,%rdx,8), %r10
    leaq    (%rcx,%r9,8), %r11

    # ymm6 = vector of ones (constant 1 per lane, for mid + 1)
    vpcmpeqq %ymm6, %ymm6, %ymm6
    vpsrlq  $63, %ymm6, %ymm6

    # no full batches at all -> scalar tail only
    cmpq    %r10, %rcx
    je      .Lscalar_tail

    # ------------------------------------------------------------------
    # Vector batch loop: 4 queries at a time, lockstep binary search.
    # ymm0 = lo, ymm1 = hi, ymm2 = keys, ymm3 = scratch / gathered value,
    # ymm4 = active mask, ymm5 = mid, ymm6 = ones, ymm7 = cond/mask.
    # ------------------------------------------------------------------
.Lbatch_loop:
    vmovdqu (%rcx), %ymm2              # keys[t..t+3]
    vpxor   %ymm0, %ymm0, %ymm0        # lo = 0
    vmovq   %rdi, %xmm1
    vpbroadcastq %xmm1, %ymm1          # hi = n

.Linner_loop:
    # active = (hi > lo); exit when no lane is active
    vpcmpgtq %ymm0, %ymm1, %ymm4       # ymm4 = (ymm1 > ymm0) = (hi > lo)
    vptest  %ymm4, %ymm4
    je      .Lbatch_store

    # mid = lo + (hi - lo) / 2   (hi - lo >= 0, so logical shift is fine)
    vpsubq  %ymm0, %ymm1, %ymm3        # ymm3 = ymm1 - ymm0 = hi - lo
    vpsrlq  $1, %ymm3, %ymm3           # ymm3 = (hi - lo) / 2
    vpaddq  %ymm3, %ymm0, %ymm5        # ymm5 = mid

    # sorted[mid] for active lanes only (gather mask = active).
    # Every active lane has lo <= mid <= hi-1 <= n-1, so the load is in bounds;
    # finished lanes (lo == hi, possibly lo == n) never touch memory.
    vpgatherqq %ymm4, (%rsi,%ymm5,8), %ymm3   # ymm3 = sorted[mid] (active lanes)

    # cond = (sorted[mid] < key)  <=>  key > sorted[mid]
    vpcmpgtq %ymm3, %ymm2, %ymm7       # ymm7 = (ymm2 > ymm3) = (key > sorted[mid])
    vpand   %ymm4, %ymm7, %ymm7        # cond &= active

    # lo += ((mid+1) - lo) & cond
    # (& all-ones copies, & 0 is no-op; no blend instruction needed)
    vpaddq  %ymm6, %ymm5, %ymm3        # ymm3 = mid + 1
    vpsubq  %ymm0, %ymm3, %ymm3        # ymm3 = mid + 1 - lo
    vpand   %ymm7, %ymm3, %ymm3        # keep only where cond
    vpaddq  %ymm3, %ymm0, %ymm0        # lo += ...   (lo = mid+1 where cond)

    # hi += (mid - hi) & (active ^ cond), i.e. hi = mid where active & !cond
    vpsubq  %ymm1, %ymm5, %ymm3        # ymm3 = ymm5 - ymm1 = mid - hi (negative)
    vpxor   %ymm4, %ymm7, %ymm7        # ymm7 = active ^ cond = active & ~cond
    vpand   %ymm7, %ymm3, %ymm3        # keep only where active & !cond
    vpaddq  %ymm3, %ymm1, %ymm1        # hi += ...   (hi = mid where active & !cond)

    jmp     .Linner_loop

.Lbatch_store:
    vmovdqu %ymm0, (%r8)               # store 4 results
    addq    $32, %rcx
    addq    $32, %r8
    cmpq    %r10, %rcx
    jne     .Lbatch_loop

    # ------------------------------------------------------------------
    # Scalar tail: q mod 4 remaining queries (also covers q < 4).
    # r9 = key, r10 = lo, rdx = hi, rax = mid.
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
