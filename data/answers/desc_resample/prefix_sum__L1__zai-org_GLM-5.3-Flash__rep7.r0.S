# void prefix_sum(long n, const long *a, long *out)
#
# System V AMD64: rdi = n, rsi = a, rdx = out
#
# Computes out[i] = a[0] + ... + a[i] for i = 0 .. n-1.
#
# Strategy:
#   - A vectorized main loop handles 4 elements (one ymm register) per
#     iteration using an AVX2 log-doubling inclusive scan inside the block,
#     plus a scalar carry (running total) broadcast into the block.
#   - A scalar tail loop (also used when n < 4) finishes the remainder.
#
# Block scan of v = [a0, a1, a2, a3] (64-bit lanes):
#   s1 = v + [0, a0, a1, a2]      -> [a0, a0+a1, a1+a2, a2+a3]
#   s2 = s1 + [0, 0, a0, a0+a1]   -> [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]
#   out = s2 + broadcast(carry)
# The shifted vectors are built with VPERMQ (qword shuffle) and VPBLENDD
# (to zero the leading lanes), then added with VPADDQ.

    .text
    .globl  prefix_sum
    .p2align 4

prefix_sum:
    # r9 = vector limit = n & ~3 (number of elements handled by ymm blocks)
    movq    %rdi, %r9
    andq    $-4, %r9

    xorl    %ecx, %ecx              # i = 0 (element index)
    xorl    %r8d, %r8d              # carry = 0 (running prefix total)
    vpxor   %ymm4, %ymm4, %ymm4     # ymm4 = zero (for blends)

    cmpq    %r9, %rcx               # n < 4 ?
    jae     .Ltail

.Lvloop:
    vmovdqu (%rsi,%rcx,8), %ymm0    # v = [a0, a1, a2, a3]

    # step 1: s1 = v + [0, a0, a1, a2]
    vpermq  $0x90, %ymm0, %ymm1     # [a0, a0, a1, a2]  (q0=q0,q1=q0,q2=q1,q3=q2)
    vpblendd $0x03, %ymm4, %ymm1, %ymm1   # zero dword0-1 -> [0, a0, a1, a2]
    vpaddq  %ymm1, %ymm0, %ymm0     # s1 = [a0, a01, a12, a23]

    # step 2: s2 = s1 + [0, 0, a0, a01]
    vpermq  $0x40, %ymm0, %ymm1     # [a0, a0, a0, a01] (q0=q0,q1=q0,q2=q0,q3=q1)
    vpblendd $0x0F, %ymm4, %ymm1, %ymm1   # zero dword0-3 -> [0, 0, a0, a01]
    vpaddq  %ymm1, %ymm0, %ymm0     # s2 = block-local inclusive scan

    # add running carry from previous blocks
    vmovq   %r8, %xmm1
    vpbroadcastq %xmm1, %ymm1       # [carry, carry, carry, carry]
    vpaddq  %ymm1, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx,%rcx,8)    # store out[i..i+3]

    # new carry = last element of the block (element i+3)
    vextracti128 $1, %ymm0, %xmm1   # high lane = [out[i+2], out[i+3]]
    vpextrq $1, %xmm1, %r8          # r8 = out[i+3]

    addq    $4, %rcx
    cmpq    %r9, %rcx
    jb      .Lvloop

.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone
    addq    (%rsi,%rcx,8), %r8      # s = carry + a[i]
    movq    %r8, (%rdx,%rcx,8)      # out[i] = s
    incq    %rcx
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret

    .size   prefix_sum, . - prefix_sum
