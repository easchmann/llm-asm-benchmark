# void prefix_sum(long n, const long *a, long *out)
#
# Computes a running prefix sum:
#     s = 0
#     for i in 0 .. n-1:
#         s += a[i]
#         out[i] = s
#
# Strategy:
#   - Vectorized part (chunks of 4 longs, AVX2):
#       For a chunk x = [a0,a1,a2,a3] with incoming carry c:
#         1) intra-lane cumulative pair sums (per 128-bit lane):
#              x += shift-right-8-bytes-with-zero-fill(x)
#              -> [a0, a0+a1, a2, a2+a3]
#         2) spread the incoming carry over the upper 128-bit lane:
#              x += [0,0,c,c]
#              -> [a0, a0+a1, a2+c, a2+a3+c]   (the prefix sums)
#         3) new carry = last element = a0+a1+a2+a3+c
#   - Scalar tail handles the remaining n & 3 elements.

    .text
    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out  (System V ABI)

    # number of elements covered by full 4-element vectors: n & ~3
    mov     r8, rdi
    and     r8, -4
    lea     r9, [rsi + r8*8]        # r9 = end pointer of vectorized part of a

    vpxor   xmm0, xmm0, xmm0        # ymm0 = zero vector
    vmovdqa ymm4, ymm0              # ymm4 = carry broadcast, initially 0

.Lvec_loop:
    cmp     rsi, r9
    jae     .Ltail

    vmovdqu ymm1, [rsi]             # x = [a0,a1,a2,a3]
    vpsrldq ymm2, ymm1, 8           # per lane: [0, low quad]
    vpaddq  ymm1, ymm1, ymm2        # [a0, a0+a1, a2, a2+a3]

    # addend = [0, 0, c, c] from carry broadcast ymm4 = [c,c,c,c]
    vpblendd ymm3, ymm0, ymm4, 0xF0 # dwords 4..7 from ymm4, 0..3 from zero
    vpaddq  ymm1, ymm1, ymm3        # [a0, a0+a1, a2+c, a2+a3+c]

    vpermq  ymm4, ymm1, 0xFF        # broadcast quad3 -> new carry vector
    vmovdqu [rdx], ymm1             # store prefix sums

    add     rsi, 32
    add     rdx, 32
    jmp     .Lvec_loop

.Ltail:
    # running scalar sum continues from the vectorized carry
    vextracti128 xmm5, ymm4, 1
    vpextrq rax, xmm5, 1            # rax = c (current total sum)

    # remaining element count: n & 3
    mov     rcx, rdi
    and     rcx, 3

.Ltail_loop:
    test    rcx, rcx
    jz      .Ldone
    add     rax, [rsi]
    mov     [rdx], rax
    add     rsi, 8
    add     rdx, 8
    dec     rcx
    jmp     .Ltail_loop

.Ldone:
    vzeroupper
    ret
