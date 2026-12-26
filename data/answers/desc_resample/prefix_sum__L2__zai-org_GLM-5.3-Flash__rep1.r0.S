# prefix_sum(long n, const long *a, long *out)
# out_i = a_0 + a_1 + ... + a_i
#
# System V AMD64: rdi = n, rsi = a, rdx = out
# Uses AVX2 for the bulk (4 qwords per iteration), scalar for the tail.
# A scalar running carry is carried across vector blocks.

    .text
    .globl prefix_sum
    .p2align 4
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor     r8d, r8d                    # r8 = carry (sum of elements before this block)
    vpxor   xmm2, xmm2, xmm2           # ymm2 = 0 (used for lane masking)

    cmp     rdi, 4
    jb      .Lscalar

.Lvec_loop:
    vmovdqu ymm0, [rsi]                 # v = [v0, v1, v2, v3]

    # Step 1: p1[i] = v[i] + v[i-1]   (lane 0 shifted-in value zeroed)
    # t = [_, v0, v1, v2]
    vpermq  ymm1, ymm0, 0x90            # [v0, v0, v1, v2]
    vpblendd ymm1, ymm1, ymm2, 0x01    # [ 0, v0, v1, v2]
    vpaddq  ymm0, ymm0, ymm1            # [v0, v0+v1, v1+v2, v2+v3]

    # Step 2: p2[i] = p1[i] + p1[i-2]
    # t = [_, _, p1_0, p1_1]
    vpermq  ymm1, ymm0, 0x40            # [p1_0, p1_0, p1_0, p1_1]
    vpblendd ymm1, ymm1, ymm2, 0x03    # [  0,    0,  p1_0, p1_1]
    vpaddq  ymm0, ymm0, ymm1            # [v0, v0+v1, v0+v1+v2, v0+v1+v2+v3]

    # Add running carry from previous blocks to all lanes
    vmovq   xmm3, r8
    vpbroadcastq ymm3, xmm3
    vpaddq  ymm0, ymm0, ymm3

    vmovdqu [rdx], ymm0

    # New carry = last element of this block's result (lane 3)
    vextracti128 xmm3, ymm0, 1
    vpextrq r8, xmm3, 1

    add     rsi, 32
    add     rdx, 32
    sub     rdi, 4
    cmp     rdi, 4
    jae     .Lvec_loop

.Lscalar:
    test    rdi, rdi
    jz      .Ldone
.Ls_loop:
    mov     rax, [rsi]
    add     rax, r8                     # running sum includes carry from vector part
    mov     r8, rax
    mov     [rdx], rax
    add     rsi, 8
    add     rdx, 8
    dec     rdi
    jnz     .Ls_loop

.Ldone:
    vzeroupper
    ret
