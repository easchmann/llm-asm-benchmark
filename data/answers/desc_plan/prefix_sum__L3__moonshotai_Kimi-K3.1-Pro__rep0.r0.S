        .text
        .globl  prefix_sum
        .type   prefix_sum, @function
prefix_sum:
        xorl    %eax, %eax              # i = 0
        movq    %rdi, %rcx
        andq    $-4, %rcx               # m = n rounded down to a multiple of 4

        vpxor   %ymm3, %ymm3, %ymm3     # zero vector
        vpxor   %ymm4, %ymm4, %ymm4     # broadcast preceding total = 0

        testq   %rcx, %rcx
        je      .Lvectors_done

.Lvector_loop:
        vmovdqu (%rsi,%rax,8), %ymm0    # [x0, x1, x2, x3]

        vpslldq $8, %ymm0, %ymm1        # [0, x0, 0, x2]
        vpaddq  %ymm1, %ymm0, %ymm0     # [x0, x0+x1, x2, x2+x3]

        vpermq  $0x55, %ymm0, %ymm2     # broadcast qword 1: x0+x1
        vpblendd $0xf0, %ymm2, %ymm3, %ymm2
                                        # [0, 0, x0+x1, x0+x1]
        vpaddq  %ymm2, %ymm0, %ymm0     # inclusive sums within this vector
        vpaddq  %ymm4, %ymm0, %ymm0     # include the preceding total

        vmovdqu %ymm0, (%rdx,%rax,8)
        vpermq  $0xff, %ymm0, %ymm4     # broadcast the new running total

        addq    $4, %rax
        cmpq    %rcx, %rax
        jb      .Lvector_loop

.Lvectors_done:
        vmovq   %xmm4, %r8              # scalar running sum

        cmpq    %rdi, %rax
        jae     .Ldone

.Lscalar_loop:
        addq    (%rsi,%rax,8), %r8
        movq    %r8, (%rdx,%rax,8)
        incq    %rax
        cmpq    %rdi, %rax
        jb      .Lscalar_loop

.Ldone:
        vzeroupper
        ret
        .size   prefix_sum, .-prefix_sum

        .section .note.GNU-stack,"",@progbits
