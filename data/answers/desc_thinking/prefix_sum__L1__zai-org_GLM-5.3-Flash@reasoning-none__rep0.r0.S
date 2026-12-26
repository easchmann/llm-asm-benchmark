# void prefix_sum(long n, const long *a, long *out)
#
# out[i] = a[0] + a[1] + ... + a[i]        (running sums)
#
# System V AMD64 ABI, GNU as, AT&T syntax.
#   rdi = n, rsi = a, rdx = out
#
# Strategy: process 4 elements per iteration. Each group of four is computed
# with two independent 2-element scans plus a broadcast of the running total
# of all previous elements (the "carry", kept in both lanes of xmm3). The
# last element of each output group equals the running total after that
# group, so the carry is refreshed with a single punpckhqdq. The remaining
# 1..3 elements are finished with a scalar loop.

    .text
    .p2align 4
    .globl  prefix_sum
    .type   prefix_sum, @function

prefix_sum:
    # carry vector: both lanes = running sum of all elements already done
    vpxor            %xmm3, %xmm3, %xmm3

.Lblock:
    cmp             $4, %rdi
    jl              .Ltail

    vmovdqu         (%rsi), %xmm0           # [ a0 | a1 ]
    vmovdqu         16(%rsi), %xmm1         # [ a2 | a3 ]

    # prefix sum inside the low pair
    vpsrldq         $8, %xmm0, %xmm2        # [  0  | a0 ]
    vpaddq          %xmm2, %xmm0, %xmm4     # [ a0  | a0+a1 ]
    vpunpckhqdq     %xmm4, %xmm4, %xmm2     # [ p1  | p1  ] (broadcast p1)

    # prefix sum inside the high pair, then add p1 to both lanes
    vpsrldq         $8, %xmm1, %xmm5        # [  0  | a2 ]
    vpaddq          %xmm5, %xmm1, %xmm6     # [ a2  | a2+a3 ]
    vpaddq          %xmm2, %xmm6, %xmm6     # [ a0+a1+a2 | a0+a1+a2+a3 ]

    # add carried-in running sum and store the group
    vpaddq          %xmm3, %xmm4, %xmm7     # out[i+0], out[i+1]
    vpaddq          %xmm3, %xmm6, %xmm8     # out[i+2], out[i+3]
    vmovdqu         %xmm7, (%rdx)
    vmovdqu         %xmm8, 16(%rdx)

    # new running sum = out[i+3]; broadcast to both lanes
    vpunpckhqdq     %xmm8, %xmm8, %xmm3

    add             $32, %rsi
    add             $32, %rdx
    sub             $4, %rdi
    jmp             .Lblock

.Ltail:
    vmovq           %xmm3, %r9              # scalar running sum
.Ltail_loop:
    test            %rdi, %rdi
    jz              .Ldone
    mov             (%rsi), %rax
    add             %rax, %r9
    mov             %r9, (%rdx)
    add             $8, %rsi
    add             $8, %rdx
    dec             %rdi
    jnz             .Ltail_loop
.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
