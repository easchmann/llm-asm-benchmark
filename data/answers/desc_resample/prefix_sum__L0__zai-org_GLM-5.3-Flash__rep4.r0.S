# prefix_sum(long n, const long *a, long *out)
# Computes running prefix sums: out[i] = a[0]+...+a[i].
#
# GNU assembler, AT&T syntax, x86-64 Linux System V ABI.
# Uses AVX2 (no AVX-512, no external calls).
#
# Strategy:
#   - Process 4 elements (one ymm, which internally is two 128-bit lanes of
#     2 qwords each) per iteration using a shift-and-add prefix network
#     within each 128-bit lane, fixing up the second lane with the first
#     lane's carry-in, then adding the running scalar carry.
#   - Remainder elements are handled scalar.

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
    .p2align 4
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xor     %r9d, %r9d                  # r9  = running total (carry), starts at 0
    mov     %rdi, %r8
    shr     $2, %r8                     # r8  = number of full 4-element blocks
    mov     %rdi, %r11
    and     $3, %r11                    # r11 = remainder element count (n & 3)

    test    %r8, %r8
    jz      .Lscalar

    .p2align 4
.Lblock:
    # Load 4 qwords: ymm0 = [e0, e1 | e2, e3]   (| = 128-bit lane boundary)
    vmovdqu (%rsi), %ymm0

    # Shift each 128-bit lane left by 8 bytes (one qword): [0, e0 | 0, e2]
    vpslldq $8, %ymm0, %ymm1
    # Add: ymm1 = [e0, e0+e1 | e2, e2+e3]  -> per-lane prefix sums
    vpaddq  %ymm0, %ymm1, %ymm1

    # Split into the two lanes
    vextracti128 $0, %ymm1, %xmm1        # xmm1 = [e0,   e0+e1]
    vextracti128 $1, %ymm1, %xmm2        # xmm2 = [e2,   e2+e3]

    # Broadcast p1 = e0+e1 (qword 1 of low lane) to both qwords of xmm3
    vpshufd $0xEE, %xmm1, %xmm3          # xmm3 = [e0+e1, e0+e1]
    # Fix up high lane: q2 += p1, q3 += p1
    vpaddq  %xmm3, %xmm2, %xmm2          # xmm2 = [e2+p1, e2+e3+p1]

    # Broadcast the running carry to both qwords
    vmovq   %r9, %xmm4
    vpbroadcastq %xmm4, %xmm5
    vpaddq  %xmm5, %xmm1, %xmm1          # [c+e0, c+e0+e1]
    vpaddq  %xmm5, %xmm2, %xmm2          # [c+e0+e1+e2, c+e0+e1+e2+e3]

    vmovdqu %xmm1, (%rdx)
    vmovdqu %xmm2, 16(%rdx)

    # New running total = old carry + p1 + (e2+e3) = qword1 of updated xmm2
    vpextrq $1, %xmm2, %r9

    add     $32, %rsi
    add     $32, %rdx
    dec     %r8
    jnz     .Lblock

.Lscalar:
    test    %r11, %r11
    jz      .Ldone
.Lsloop:
    add     (%rsi), %r9                 # total += a[i]
    mov     %r9, (%rdx)                 # out[i] = total
    add     $8, %rsi
    add     $8, %rdx
    dec     %r11
    jnz     .Lsloop

.Ldone:
    ret

    .size   prefix_sum, .-prefix_sum
