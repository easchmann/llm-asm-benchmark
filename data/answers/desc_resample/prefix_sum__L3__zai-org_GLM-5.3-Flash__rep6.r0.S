# prefix_sum(long n, const long *a, long *out)
# Stores in out[i] the sum a[0] + ... + a[i].
#
# Strategy: process 8 elements (one AVX2 ymm register) per iteration.
# ymm0 holds the running prefix sum of all elements seen so far,
# replicated in all 4 lanes. For each block:
#   - load 8 elements, add the running sum (vector prepend sum),
#   - store the 8 results,
#   - horizontally reduce the block to one scalar (the block total)
#     and add it (broadcast) into the running sum.
# Remaining tail elements (n % 8) are handled with a scalar loop,
# seeded by the scalar running sum extracted from ymm0 (all lanes equal).

    .text
    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    mov     rcx, rdi
    shr     rcx, 3              # rcx = number of full 8-element blocks
    mov     r9, rdi
    and     r9, 7               # r9 = tail element count (n % 8)

    vpxor   xmm0, xmm0, xmm0    # ymm0 = running prefix sum, all lanes = 0

    test    rcx, rcx
    jz      .Ltail

.Lblock:
    vmovdqu ymm1, [rsi]         # load 8 elements (a may be unaligned)
    vpaddq  ymm1, ymm1, ymm0    # add running prefix sum to each lane
    vmovdqu [rdx], ymm1         # store 8 results

    # horizontal sum of the block into the low 64 bits of xmm2
    vextracti128 xmm2, ymm1, 1
    vpaddq  xmm2, xmm2, xmm1    # xmm2[63:0] = block total

    # running sum += block total (broadcast across all lanes of ymm0)
    vpbroadcastq ymm3, xmm2
    vpaddq  ymm0, ymm0, ymm3

    add     rsi, 64
    add     rdx, 64
    dec     rcx
    jnz     .Lblock

.Ltail:
    # ymm0 lanes are all identical; extract scalar running sum
    vmovq   r10, xmm0

    test    r9, r9
    jz      .Ldone

.Lscalar:
    add     r10, [rsi]          # running sum += a[i]
    mov     [rdx], r10          # out[i] = running sum
    add     rsi, 8
    add     rdx, 8
    dec     r9
    jnz     .Lscalar

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, . - prefix_sum
