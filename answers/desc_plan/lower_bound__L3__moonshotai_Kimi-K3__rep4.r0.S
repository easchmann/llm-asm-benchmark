# lower_bound.S
#
# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#
# System V AMD64:
#   rdi = n        (> 0)
#   rsi = sorted   (n longs, non-decreasing)
#   rdx = q        (> 0)
#   rcx = keys     (q longs)
#   r8  = idx      (q longs, output only)
#
# For each key, computes the index of the first element of sorted that is
# not smaller than the key (or n if there is none).
#
# Strategy: branchless binary search, 4 keys at a time with AVX2.
# The loop trip counts of the search depend only on n, so all four lanes
# advance in lockstep; probes are read with vpgatherqq. The tail chunk
# (q % 4) uses vmaskmovpd for a fault-suppressed partial load/store, and
# its garbage lanes still only probe in-bounds indices (0 <= b, b+c <= n
# is an invariant, so all gathers touch sorted[0 .. n-1]).
#
# Register use:
#   r9   = i (first key index of current chunk; byte stride 8*i)
#   r10  = scalar half inside the search; scratch for rem during setup
#   r11  = q & -4 (start index of the tail chunk)
#   rax  = scalar count c during the search
#   ymm0 = current 4 keys
#   ymm1 = per-lane base index b (becomes the result)
#   ymm2 = broadcast half
#   ymm3 = gather destination (probe values)
#   ymm4 = transient mask (gather mask -> compare mask -> addend)
#   ymm5 = constant 1 in every lane
#   ymm6 = probe indices b + half
#   ymm7 = lane index constant [0,1,2,3] (setup only)
#   ymm9 = tail mask (first q%4 lanes all-ones)
#   ymm10 = active chunk mask (all-ones, tail mask for last chunk)
#
# No callee-saved registers, no stack use, no calls.

    .text
    .p2align 4
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:

    # ---- one-time setup -------------------------------------------------
    movq    %rdx, %r11
    andq    $-4, %r11                 # r11 = q & -4 (tail chunk start)
    movq    %rdx, %r10
    andq    $3, %r10                  # r10 = rem = q % 4

    vpcmpeqd %ymm5, %ymm5, %ymm5
    vpsrlq  $63, %ymm5, %ymm5         # ymm5 = [1,1,1,1]

    vmovq   %r10, %xmm9
    vpbroadcastq %xmm9, %ymm9         # ymm9 = rem in every lane
    vmovdqa .Llane_idx(%rip), %ymm7   # ymm7 = [0,1,2,3]
    vpcmpgtq %ymm7, %ymm9, %ymm9      # ymm9 = (rem > laneIdx): tail mask

    vpcmpeqd %ymm10, %ymm10, %ymm10   # ymm10 = all ones (full chunk mask)

    xorl    %r9d, %r9d                # i = 0

    # ---- outer loop: one chunk of 4 keys per iteration ------------------
.Louter:
    cmpq    %rdx, %r9
    jae     .Ldone

    cmpq    %r11, %r9                 # entering the tail chunk?
    jne     1f                        # (can happen at most once; when
    vmovdqa %ymm9, %ymm10             #  q%4==0, r11==q and loop exits first)
1:
    vmaskmovpd (%rcx,%r9,8), %ymm10, %ymm0   # load keys; tail lanes -> 0
    vpxor   %ymm1, %ymm1, %ymm1              # b = 0 in all lanes
    movq    %rdi, %rax                       # c = n

    # ---- inner loop: branchless binary search, all lanes in lockstep ----
.Linner:
    cmpq    $1, %rax
    jbe     .Lfinal                   # while (c > 1)

    movq    %rax, %r10
    shrq    $1, %r10                  # half = c >> 1  (same in every lane)
    vmovq   %r10, %xmm2
    vpbroadcastq %xmm2, %ymm2         # ymm2 = half x4
    vpaddq  %ymm2, %ymm1, %ymm6       # probe index = b + half (<= n-1)
    vpcmpeqd %ymm4, %ymm4, %ymm4      # rebuild all-ones mask (gather zeroes it)
    vpgatherqq %ymm4, (%rsi,%ymm6,8), %ymm3
    vpcmpgtq %ymm3, %ymm0, %ymm4      # ones where key > sorted[b+half]
    vpand   %ymm2, %ymm4, %ymm4       # keep half only where condition true
    vpaddq  %ymm4, %ymm1, %ymm1       # b += half if sorted[b+half] < key
    subq    %r10, %rax                # c -= half   (c = ceil(c/2))
    jmp     .Linner

    # ---- final correction: b += (sorted[b] < key) -----------------------
.Lfinal:
    vpcmpeqd %ymm4, %ymm4, %ymm4      # rebuild all-ones gather mask
    vpgatherqq %ymm4, (%rsi,%ymm1,8), %ymm3   # gather sorted[b]
    vpcmpgtq %ymm3, %ymm0, %ymm4      # ones where key > sorted[b]
    vpand   %ymm5, %ymm4, %ymm4       # turn -1 into +1
    vpaddq  %ymm4, %ymm1, %ymm1       # result index

    vmaskmovpd %ymm1, %ymm10, (%r8,%r9,8)     # store results (tail: partial)
    addq    $4, %r9
    jmp     .Louter

.Ldone:
    vzeroupper
    ret
    .size   lower_bound, .-lower_bound

    .section .rodata
    .p2align 5
.Llane_idx:
    .quad   0
    .quad   1
    .quad   2
    .quad   3

    .section .note.GNU-stack,"",@progbits
