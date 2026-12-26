# void prefix_sum(long n, const long *a, long *out)
#
# Computes running sums: out[i] = a[0] + ... + a[i].
#
# Strategy:
#   - Main loop processes 4 qwords per iteration with AVX2.
#     Within each block the prefix sums are built with two
#     shift-and-add steps (shift by 1 lane, then by 2 lanes),
#     where the "shifted" vector is produced with vpermq and
#     the unused low lanes are zeroed with vpblendd against a
#     zero vector.
#   - A carry (running total of all previously processed
#     elements) is kept as a broadcast qword and added to every
#     block; the new carry (last lane of the block result) is
#     extracted and re-broadcast each iteration.
#   - The remainder (n mod 4) is finished with a scalar loop.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# rdi = n, rsi = a, rdx = out

    .text
    .globl prefix_sum
    .p2align 4
prefix_sum:
        mov     r8, rdi                     # save n
        shr     r8, 2                       # number of full 4-element blocks
        vpxor   xmm0, xmm0, xmm0            # carry broadcast = 0 (zeroes full ymm0)
        vpxor   xmm15, xmm15, xmm15         # zero vector used for blending
        test    r8, r8
        jz      .Ltail

.Lvloop:                                    # rsi -> next 4 a[] elements, rdx -> next out[] elements
        vmovdqu ymm1, [rsi]                 # t  = (a0, a1, a2, a3)

        # --- step 1: add t shifted by 1 lane ---
        vpermq  ymm2, ymm1, 0x90            # (a0, a0, a1, a2)
        vpblendd ymm2, ymm2, ymm15, 0x01    # lane0 -> 0  =>  (0, a0, a1, a2)
        vpaddq  ymm2, ymm1, ymm2            # s1 = (a0, a0+a1, a1+a2, a2+a3)

        # --- step 2: add s1 shifted by 2 lanes ---
        vpermq  ymm3, ymm2, 0x40            # (s1_0, s1_0, s1_0, s1_1)
        vpblendd ymm3, ymm3, ymm15, 0x03    # lanes 0,1 -> 0  =>  (0, 0, s1_0, s1_1)
        vpaddq  ymm2, ymm3, ymm2            #    = (a0, a0+a1, a0+a1+a2, a0+a1+a2+a3)

        # --- add carry from previous blocks ---
        vpaddq  ymm2, ymm2, ymm0
        vmovdqu [rdx], ymm2                 # store out[i..i+3]

        add     rsi, 32
        add     rdx, 32

        # --- update carry: broadcast last lane (p3) ---
        vextracti128 xmm1, ymm2, 1          # (p2, p3)
        vpsrldq xmm1, xmm1, 8               # lane0 = p3
        vpbroadcastq xmm0, xmm1             # (p3, p3)
        vpbroadcastq ymm0, xmm0             # (p3, p3, p3, p3)

        dec     r8
        jnz     .Lvloop

.Ltail:
        vmovq   rcx, xmm0                   # scalar carry (running sum)
        mov     r9, rdi
        and     r9, 3                       # remainder count
        jz      .Ldone

.Ltloop:
        mov     rax, [rsi]
        add     rcx, rax
        mov     [rdx], rcx
        add     rsi, 8
        add     rdx, 8
        dec     r9
        jnz     .Ltloop

.Ldone:
        vzeroupper
        ret
