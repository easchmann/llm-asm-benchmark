# void prefix_sum(long n, const long *a, long *out)
# out_i = a_0 + a_1 + ... + a_i
#
# Strategy: process 4 elements per iteration with AVX2.
# 1. Compute the inclusive 4-lane prefix sum within the vector
#    using two log2(4) shift-and-add steps.
# 2. Add the running carry (sum of all previous elements).
# 3. Store, then extract lane 3 as the new carry.
# Remaining 1..3 elements handled with a scalar tail loop.

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
    .p2align 4
prefix_sum:
    # %rdi = n, %rsi = a, %rdx = out
    xor     %ecx, %ecx              # carry = 0
    mov     %rdi, %rax              # remaining count
    vpxor   %ymm3, %ymm3, %ymm3     # ymm3 = zero (for blends)

.vector:
    cmp     $4, %rax
    jl      .tail

    vmovdqu (%rsi), %ymm0           # t = [a_i, a_i+1, a_i+2, a_i+3]
    vmovdqa %ymm0, %ymm1

    # step 1: add signal shifted left by one lane (lane 0 zeroed)
    vpermq  $0x90, %ymm1, %ymm2     # [*, t0, t1, t2]
    vpblendd $0x01, %ymm3, %ymm2, %ymm2   # [0, t0, t1, t2]
    vpaddq  %ymm2, %ymm1, %ymm1     # u = [t0, t0+t1, t1+t2, t2+t3]

    # step 2: add signal shifted left by two lanes (lanes 0,1 zeroed)
    vpermq  $0x40, %ymm1, %ymm2     # [u0, u1, u0, u1]
    vpblendd $0x0C, %ymm2, %ymm3, %ymm2   # [0, 0, u0, u1]
    vpaddq  %ymm2, %ymm1, %ymm1     # full 4-lane inclusive prefix

    # add running carry from previous chunks
    vmovq   %rcx, %xmm4
    vpbroadcastq %xmm4, %ymm4
    vpaddq  %ymm4, %ymm1, %ymm1     # out = prefix + carry

    vmovdqu %ymm1, (%rdx)

    # new carry = lane 3 (last element of the chunk's prefix sum)
    vextracti128 $1, %ymm1, %xmm4
    vpextrq $1, %xmm4, %rcx

    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rax
    jmp     .vector

.tail:
    test    %rax, %rax
    je      .done
    add     (%rsi), %rcx            # carry += a_i
    mov     %rcx, (%rdx)            # out_i = carry
    add     $8, %rsi
    add     $8, %rdx
    sub     $1, %rax
    jmp     .tail

.done:
    vzeroupper
    ret

    .size   prefix_sum, . - prefix_sum
