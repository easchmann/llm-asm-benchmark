# lower_bound - vectorized (4 queries per batch) binary search, AVX2.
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

    # ymm6 = vector of 1s (for mid + 1)
    vpcmpeqq %ymm6, %ymm6, %ymm6
    vpsrlq  $63, %ymm6, %ymm6

    # skip vector loop when there are no full batches
    cmpq    %r10, %rcx
    je      .Lscalar_tail

    # ------------------------------------------------------------------
    # Vector batch loop: 4 queries at a time, lockstep binary search.
    # ymm0 = lo, ymm1 = hi, ymm2 = keys, ymm3 = gathered sorted[mid],
    # ymm4 = active mask, ymm5 = mid, ymm6 = ones, ymm7 = cond/mask.
    # ------------------------------------------------------------------
.Lbatch_loop:
    vmovdqu (%rcx), %ymm2              # keys[t..t+3]
    vpxor   %ymm0, %ymm0, %ymm0        # lo = 0
    vmovq   %rdi, %xmm1
    vpbroadcastq %xmm1, %ymm1          # hi = n

.Linner_loop:
    # active = (hi > lo); exit when no lane is active
    vpcmpgtq %ymm0, %ymm1, %ymm4
    vptest  %ymm4, %ymm4
    je      .Lbatch_store

    # mid = lo + (hi - lo) / 2   (hi - lo >= 0, so logical shift is fine)
    vpsubq  %ymm0, %ymm1, %ymm3
    vpsrlq  $1, %ymm3, %ymm3
    vpaddq  %ymm0, %ymm3, %ymm5        # ymm5 = mid

    # sorted[mid] for the active lanes only.
    # Every active lane satisfies lo <= mid <= hi-1 <= n-1, hence in bounds;
    # finished lanes (lo == hi, mask 0) never touch memory at all, which also
    # protects lanes whose final lo == n.
    vpgatherqq %ymm4, (%rsi,%ymm5,8), %ymm3

    # cond = (sorted[mid] < key)  <=>  key > sorted[mid]
    vpcmpgtq %ymm3, %ymm2, %ymm7
    # restrict condition to active lanes: cond &= active
    vpand   %ymm4, %ymm7, %ymm7

    # lo = mid + 1 where cond(active) holds
    vpaddq  %ymm6, %ymm5, %ymm3        # mid + 1
    vpblendvb %ymm7, %ymm0, %ymm3, %ymm0
    # hi = mid where active & !cond  (mask = active ^ (cond & active))
    vpxor   %ymm4, %ymm7, %ymm7
    vpblendvb %ymm7, %ymm1, %ymm5, %ymm1

    jmp     .Linner_loop

.Lbatch_store:
    vmovdqu %ymm0, (%r8)               # store 4 results (first index >= key)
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
    subq    %r10, %rax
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
.Lsize lower_bound, .-lower_bound
