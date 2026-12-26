# lower_bound.S
#
# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For every key, stores the index of the first element of `sorted` that is
# >= key, or n if no such element exists.
#
# Strategy: process 4 keys at a time with an AVX2 branchless binary search
# (per-lane lo/hi, per-lane gather of sorted[mid]), plus a scalar fallback
# for the 0..3 remaining keys.
#
# GNU as, AT&T syntax, x86-64 System V, Linux.

    .text
    .globl  lower_bound
    .type   lower_bound, @function

# Register map (scalar):
#   rdi = n                 r10 = remaining key count
#   rsi = sorted            rcx = current keys pointer
#   r8  = current idx ptr
#
# Register map (vector, inner search):
#   ymm0 = keys             ymm9 = done mask (lo == hi)
#   ymm1 = gathered sorted[mid]
#   ymm2 = mid              ymm10 = mid + 1
#   ymm3 = active mask      ymm8  = hi - lo scratch
#   ymm4 = cmp/effect mask
#   ymm5 = lo (per lane)    ymm6 = hi (per lane)
#   ymm11 = all-ones constant

lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
    movq    %rdx, %r10                  # r10 = q (remaining keys)

    # ymm11 = all ones (broadcast constant, created by self-compare)
    vpcmpeqq %ymm11, %ymm11, %ymm11

.Lblock:
    cmpq    $4, %r10
    jl      .Ltail

    # Load 4 keys, initialize per-lane lo = 0, hi = n.
    vmovdqu (%rcx), %ymm0               # keys[k..k+3]
    vpxor   %ymm5, %ymm5, %ymm5         # lo = 0
    vmovq   %rdi, %xmm6
    vpbroadcastq %xmm6, %ymm6           # hi = n

.Lsearch:
    vpcmpeqq %ymm6, %ymm5, %ymm9        # done = (lo == hi)
    vpmovmskb %ymm9, %eax
    cmpl    $-1, %eax                   # all four lanes converged?
    je      .Lstore

    vpsubq  %ymm5, %ymm6, %ymm8         # hi - lo
    vpsrlq  $1, %ymm8, %ymm8            # (hi - lo) / 2  (>= 0, logical shift ok)
    vpaddq  %ymm5, %ymm8, %ymm2         # mid = lo + (hi - lo)/2, lo <= mid < hi

    vpandn  %ymm11, %ymm9, %ymm3        # active = ~done  (suppress OOB access
                                                #  for converged lanes)
    # Gather sorted[mid] only for active lanes (masked-off lanes never
    # dereference memory, so mid == n in converged lanes is harmless).
    vpgatherqq %ymm3, (%rsi,%ymm2,8), %ymm1

    vpcmpgtq %ymm1, %ymm0, %ymm4        # key > sorted[mid]  (signed)
    vpand   %ymm3, %ymm4, %ymm4         # eff = active & (key > sorted[mid])

    vpaddq  %ymm11, %ymm2, %ymm10       # mid + 1
    vpblendvb %ymm4, %ymm10, %ymm5, %ymm5   # lo = eff ? mid+1 : lo
    vpblendvb %ymm4, %ymm6,  %ymm2, %ymm6   # hi = eff ? hi   : mid
    jmp     .Lsearch

.Lstore:
    vmovdqu %ymm5, (%r8)                # store the four results
    addq    $32, %rcx
    addq    $32, %r8
    subq    $4, %r10
    jmp     .Lblock

.Ltail:
    testq   %r10, %r10
    je      .Lend

    # Scalar binary search for one key.
    movq    (%rcx), %rdx                # rdx = key
    xorl    %r11d, %r11d                # r11 = lo = 0
    movq    %rdi, %r9                   # r9  = hi = n
.Lssearch:
    cmpq    %r9, %r11
    jae     .Lswrite                    # lo >= hi -> done (both are counts)
    movq    %r9, %rax
    subq    %r11, %rax
    shrq    $1, %rax
    addq    %r11, %rax                  # rax = mid = lo + (hi - lo)/2
    cmpq    (%rsi,%rax,8), %rdx         # key - sorted[mid]
    jg      .Lsgo_right                 # sorted[mid] < key -> go right
    movq    %rax, %r9                   # else hi = mid
    jmp     .Lssearch
.Lsgo_right:
    leaq    1(%rax), %r11               # lo = mid + 1
    jmp     .Lssearch
.Lswrite:
    movq    %r11, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    subq    $1, %r10
    jne     .Ltail

.Lend:
    ret

    .size   lower_bound, .-lower_bound
