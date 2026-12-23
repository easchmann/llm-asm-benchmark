# void prefix_sum(long n, const long *a, long *out)
#
# SysV ABI:  rdi = n, rsi = a, rdx = out
# out[i] = a[0] + ... + a[i]      (64-bit two's complement, wrapping)
#
# Vector part (AVX2, 4 longs per ymm): intra-block scan via permutes +
# packed adds, then add broadcast of the scalar running total.
# Scalar part: the last n&3 elements.
#
# Note: instead of the plan's vpblendd against a zero register (which needs
# the 32-bit blend mask immediate), the low lane is zeroed with `vpand`
# against a mask kept in ymm5.  vpand is symmetric in its sources, so the
# result does not depend on operand-ordering conventions.  (This variant is
# explicitly allowed by the plan.)  No callee-saved registers, no calls,
# no stack frame: only caller-saved registers are touched.

        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
        .p2align 5
prefix_sum:
        movq    %rdi, %rcx
        shrq    $2, %rcx                # rcx = n >> 2  (full 4-element blocks)
        movq    %rdi, %r8
        andq    $3, %r8                 # r8  = n & 3   (leftover elements)
        xorl    %eax, %eax              # rax = acc = 0

        vmovdqu .Lpsum_mask(%rip), %ymm5        # mask = [0, -1, -1, -1]

        testq   %rcx, %rcx
        jz      .Lpsum_tail             # fewer than 4 elements

        .p2align 4
.Lpsum_vec:
        vmovdqu         (%rsi), %ymm0           # v   = [v0,v1,v2,v3]
        vpermq          $0x93, %ymm0, %ymm2     #     = [v3,v0,v1,v2]
        vpand           %ymm5, %ymm2, %ymm2     #     = [0 ,v0,v1,v2]
        vpaddq          %ymm2, %ymm0, %ymm1     # t   = [v0, v0+v1, v1+v2, v2+v3]
        vperm2i128      $0x08, %ymm1, %ymm1, %ymm2  #     = [0, 0, t0, t1]
        vpaddq          %ymm2, %ymm1, %ymm1     # block-local prefix sums

        vmovq           %rax, %xmm3
        vpbroadcastq    %xmm3, %ymm3            # [acc]*4
        vpaddq          %ymm3, %ymm1, %ymm1     # final outputs of this block

        vmovdqu         %ymm1, (%rdx)           # store out[i..i+3]
        vextracti128    $0x01, %ymm1, %xmm2     # xmm2 = [p2,p3]
        vpextrq         $0x01, %xmm2, %rax      # acc  = p3

        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rcx
        jnz     .Lpsum_vec

.Lpsum_tail:
        testq   %r8, %r8
        jz      .Lpsum_done

        .p2align 4
.Lpsum_sca:
        addq    (%rsi), %rax
        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r8
        jnz     .Lpsum_sca

.Lpsum_done:
        ret
        .size   prefix_sum, .-prefix_sum

# Mask used to clear lane 0 after the lane rotate: qword 0 = 0, others = -1.
        .section .rodata
        .p2align 5
.Lpsum_mask:
        .quad   0
        .quad   -1
        .quad   -1
        .quad   -1

        .section .note.GNU-stack,"",@progbits
