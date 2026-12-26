# ---------------------------------------------------------------------------
# void prefix_sum(long n, const long *a, long *out)
#
# System V AMD64 (Linux):  n -> %rdi,  a -> %rsi,  out -> %rdx
#
# Computes out[i] = a[0] + ... + a[i] for i = 0 .. n-1.
#
# Strategy:
#   * AVX2 main loop: 4 int64 per iteration.  Each block of 4 values is
#     inclusive-scanned across the 4 SIMD lanes (two Hillis-Steele rounds
#     built from vpermq / vpaddq / vpblendd), then the running carry
#     (sum of all preceding blocks, held as a broadcast in %ymm7) is added.
#     The new carry is the last lane of the stored block, extracted with
#     vpermq $0xff.
#   * A scalar tail loop handles the remaining n % 4 elements.
#
# Uses only SSE/AVX/AVX2 instructions (no AVX-512), calls no functions.
# ---------------------------------------------------------------------------

        .text
        .p2align 4
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        xorl    %eax, %eax              # scalar running sum = 0 (for tail)
        vpxor   %ymm7, %ymm7, %ymm7     # ymm7 = broadcast carry = 0

        cmpq    $4, %rdi                # n >= 4 ?
        jb      .Ltail

        # ---------------- main loop: 4 elements per iteration ----------------
.Lvec_loop:
        vmovdqu (%rsi), %ymm0           # v = [e0, e1, e2, e3]

        # inclusive scan across the 4 lanes (Hillis-Steele, 2 steps)
        vpermq  $0x90, %ymm0, %ymm1     # t = [e0, e0, e1, e2]
        vpaddq  %ymm0, %ymm1, %ymm1     #     [2e0, e0+e1, e1+e2, e2+e3]
        vpblendd $0x03, %ymm0, %ymm1, %ymm0
                                        # ->  [e0, e0+e1, e1+e2, e2+e3]
        vpermq  $0x40, %ymm0, %ymm1     # t = [e0, e0, e0, e0+e1]
        vpaddq  %ymm0, %ymm1, %ymm1     # lanes 2,3 now hold the full scan
        vpblendd $0x0f, %ymm0, %ymm1, %ymm0
                                        # ->  [e0, e0+e1, e0+e1+e2, ...+e3]

        # add carry from all preceding elements and store the block
        vpaddq  %ymm7, %ymm0, %ymm0     # out = scan + broadcast(carry)
        vmovdqu %ymm0, (%rdx)           # store 4 results

        # new carry = last lane of this block (sum through its last element)
        vpermq  $0xff, %ymm0, %ymm7     # ymm7 = broadcast(out[i+3])

        addq    $32, %rsi
        addq    $32, %rdx
        subq    $4, %rdi
        cmpq    $4, %rdi
        jae     .Lvec_loop

        vmovq   %xmm7, %rax             # scalar carry for remaining elements

        # ---------------- scalar tail: up to 3 elements ----------------
.Ltail:
        testq   %rdi, %rdi
        je      .Ldone
.Ltail_loop:
        addq    (%rsi), %rax            # running sum += a[i]
        movq    %rax, (%rdx)            # out[i] = running sum
        addq    $8, %rsi
        addq    $8, %rdx
        subq    $1, %rdi
        jne     .Ltail_loop
.Ldone:
        vzeroupper
        ret

        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
