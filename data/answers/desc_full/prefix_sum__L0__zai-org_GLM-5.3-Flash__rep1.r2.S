# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
#
# Strategy: process 4 elements per iteration with AVX2.
# For each block x = [a0,a1,a2,a3]:
#   step 1: t = x + (x byte-shifted right by 8 within each 128-bit lane)
#           t = [a0, a0+a1, a2, a2+a3]
#   step 2: t = t + [0,0, t_low, t_low]   (cross-lane add via vperm2i128 with zero)
#           t = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
# then add the broadcast scalar running sum s, store, and carry lane 3 into s
# for the next block. Any remainder (n % 4) is handled by a scalar loop.
#
# NOTE: comparisons against (n - 3) / n must be SIGNED, because derived
# values (like n - 3) may be negative for small n. Using unsigned
# comparisons (jae/jb) would treat the wrapped value as huge.

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    # rax = running scalar sum s (start at 0)
    xorl    %eax, %eax

    # rcx = index i
    xorl    %ecx, %ecx

    # r8 = n - 3 : last valid start index of a full 4-element block
    # (loop condition: i < n-3 signed, i.e. i+4 <= n)
    leaq    -3(%rdi), %r8
    cmpq    %r8, %rcx
    jge     .Ltail                  # signed: skips loop when n < 4

    # ymm3 = zero (used for the cross-lane shift step)
    vpxor   %ymm3, %ymm3, %ymm3

    # initial broadcast of s = 0 into ymm0
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm0

.Lvec_loop:
    # load 4 elements a[i .. i+3]
    vmovdqu (%rsi,%rcx,8), %ymm1

    # intra-pair prefix: [0,a0 | 0,a2] + [a0,a1 | a2,a3]
    vpsrldq $8, %ymm1, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm1      # [a0, a0+a1 | a2, a2+a3]

    # cross-lane prefix: [0,0 | a0, a0+a1] added to above
    vperm2i128 $0x20, %ymm3, %ymm1, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm1      # [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # add carried-in running sum broadcast
    vpaddq  %ymm0, %ymm1, %ymm1

    # store out[i .. i+3]
    vmovdqu %ymm1, (%rdx,%rcx,8)

    # new running sum = lane 3 of result
    vextracti128 $1, %ymm1, %xmm1
    vpextrq $1, %xmm1, %rax
    # re-broadcast for next block
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm0

    # i += 4
    addq    $4, %rcx
    cmpq    %r8, %rcx
    jl      .Lvec_loop              # signed: i < n-3

.Ltail:
    # scalar loop for remaining elements: i < n
    cmpq    %rdi, %rcx
    jge     .Ldone
.Ltail_loop:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   prefix_sum, . - prefix_sum

    .section .note.GNU-stack,"",@progbits
