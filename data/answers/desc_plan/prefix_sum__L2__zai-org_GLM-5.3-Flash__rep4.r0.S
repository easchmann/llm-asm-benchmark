# prefix_sum(long n, const long *a, long *out)
# System V ABI: rdi = n, rsi = a, rdx = out
# Computes out[i] = a[0] + a[1] + ... + a[i]  for 0 <= i < n.
# Uses AVX2: blocks of 4 int64 lanes are scanned with a Kogge-Stone
# style permutation/add network, a running carry (r8) accumulates the
# total of all previous blocks, and a scalar loop handles the tail.

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        # rdi = n (>= 1), rsi = a, rdx = out
        vpxor   xmm3, xmm3, xmm3        # ymm3 = zero (for blends)
        xor     r8d, r8d                # r8 = carry = 0
        mov     rcx, rdi                # rcx = n
        and     rdi, 3                  # rdi = n & 3  (tail element count)
        shr     rcx, 2                  # rcx = n >> 2 (full 4-lane block count)
        je      .Ltail                  # no full blocks -> scalar only

.Lvec_loop:
        # Load block [a4k .. a4k+3]
        vmovdqu ymm0, [rsi]

        # --- local scan step 1: shift by one lane ---
        # ymm1 = (l0, l0, l1, l2)
        vpermq  ymm1, ymm0, 0x90
        # zero lane 0: ymm1 = (0, a0, a1, a2)
        vpblendd ymm1, ymm1, ymm3, 0x01
        # ymm0 = (a0, a0+a1, a1+a2, a2+a3)
        vpaddq  ymm0, ymm0, ymm1

        # --- local scan step 2: shift by two lanes ---
        # ymm1 = (l0, l0, l1, l1)
        vpermq  ymm1, ymm0, 0x40
        # zero lanes 0-1: ymm1 = (0, 0, s0, s1)
        vpblendd ymm1, ymm1, ymm3, 0x03
        # ymm0 = full inclusive 4-lane scan
        vpaddq  ymm0, ymm0, ymm1

        # --- inject running carry from previous blocks ---
        vmovq   xmm1, r8
        vpbroadcastq ymm1, xmm1
        vpaddq  ymm0, ymm0, ymm1

        # store out[4k .. 4k+3]
        vmovdqu [rdx], ymm0

        # --- update carry with lane 3 of the block result ---
        vextracti128 xmm2, ymm0, 1
        vpextrq r8, xmm2, 1

        add     rsi, 32
        add     rdx, 32
        sub     rcx, 1
        jne     .Lvec_loop

.Ltail:
        # handle remaining 0..3 elements with the scalar carry
        test    rdi, rdi
        je      .Ldone
.Ltail_loop:
        mov     rax, [rsi]
        add     rax, r8
        mov     [rdx], rax
        mov     r8, rax
        add     rsi, 8
        add     rdx, 8
        sub     rdi, 1
        jne     .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum
