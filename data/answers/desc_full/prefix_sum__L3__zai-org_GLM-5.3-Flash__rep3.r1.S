# void prefix_sum(long n, const long *a, long *out)
# GNU assembler (AT&T syntax), x86-64 System V, no AVX-512.
#
# Previous bug: VPSLLDQ on a YMM register shifts each 128-bit LANE
# independently (it never shifts the whole 256-bit register), so the
# cross-lane part of the prefix sum was never formed. Fixed by
# processing the two 128-bit halves in XMM registers explicitly and
# adding the low half's total to the high half 'by hand'.
#
# Strategy:
#   - 4 elements (one YMM) per iteration, split into two XMM lanes.
#   - Per-lane prefix: vpslldq $8 + vpaddq turns [p,q] into [p, p+q].
#   - Low lane's total (qword 1) is broadcast and added into the high
#     lane, giving the full 4-element prefix.
#   - A scalar running carry (sum of all previous elements) is
#     broadcast and added to both lanes, then updated with the high
#     lane's qword 1, which already equals carry + total of the vector.
#   - Remaining < 4 elements are finished with a scalar loop.
#   - Unaligned-safe loads/stores (vmovdqu); no calls; no AVX-512.

    .text
    .globl prefix_sum
    .type  prefix_sum, @function

prefix_sum:
    # rdi = n, rsi = a, rdx = out
    lea    -4(%rdi), %r9            # r9 = n - 4 (last valid vector start)
    xor    %ecx, %ecx               # rcx = element index i = 0
    xor    %r8d, %r8d               # r8 = running carry (sum of previous elems)

    cmp    %r9, %rcx                # i <= n-4 ?
    jg     .Ltail

.Lloop:
    vmovdqu (%rsi,%rcx,8), %ymm0    # ymm0 = [x0, x1 | x2, x3]
    vextracti128 $1, %ymm0, %xmm1   # xmm1 = [x2, x3]

    # --- low lane prefix: [x0, x1] -> [x0, x0+x1]
    vpslldq $8, %xmm0, %xmm2        # [0, x0]
    vpaddq  %xmm2, %xmm0, %xmm0     # [x0, s0]   (s0 = x0+x1)

    # --- high lane prefix: [x2, x3] -> [x2, x2+x3]
    vpslldq $8, %xmm1, %xmm2        # [0, x2]
    vpaddq  %xmm2, %xmm1, %xmm1     # [x2, s1]   (s1 = x2+x3)

    # --- propagate low lane's total into the high lane
    vpunpckhqdq %xmm0, %xmm0, %xmm3 # [s0, s0]
    vpaddq  %xmm3, %xmm1, %xmm1     # [x0+x1+x2, x0+x1+x2+x3]

    # --- add scalar running carry to both lanes
    vmovq   %r8, %xmm2              # carry -> xmm
    vpbroadcastq %xmm2, %xmm2       # broadcast carry
    vpaddq  %xmm2, %xmm0, %xmm0     # low lane final values
    vpaddq  %xmm2, %xmm1, %xmm1     # high lane final values

    # --- store 4 results
    vinserti128 $1, %xmm1, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx,%rcx,8)

    # --- new carry = old carry + total of this vector
    #     (qword 1 of xmm1 is exactly old-carry + x0+x1+x2+x3)
    vpextrq $1, %xmm1, %r8

    add    $4, %rcx
    cmp    %r9, %rcx
    jle    .Lloop

.Ltail:
    cmp    %rdi, %rcx               # i < n ?
    jge    .Ldone
    mov    (%rsi,%rcx,8), %rax
    add    %r8, %rax
    mov    %rax, (%rdx,%rcx,8)
    mov    %rax, %r8                # carry += a[i]
    inc    %rcx
    jmp    .Ltail

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, . - prefix_sum
