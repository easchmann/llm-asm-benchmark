.section .rodata
.p2align 4
.Lprefix_sum_mask:
    .quad 0, 0, -1, -1

.text
.p2align 4
.globl prefix_sum
.type prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    movq    %rdi, %r8
    andq    $-4, %r8                # Number of elements in full vectors
    xorl    %ecx, %ecx              # Element index
    xorl    %eax, %eax              # Scalar running sum for the tail
    vpxor   %ymm2, %ymm2, %ymm2     # Broadcast sum of preceding vectors

    testq   %r8, %r8
    je      .Ltail_test

    vmovdqu .Lprefix_sum_mask(%rip), %ymm3

.Lvector_loop:
    vmovdqu (%rsi,%rcx,8), %ymm0    # [a0, a1, a2, a3]

    # Prefix sums within each 128-bit lane.
    vpslldq $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0     # [a0, a0+a1, a2, a2+a3]

    # Add the total of the low lane to both elements of the high lane.
    vpermq  $0x55, %ymm0, %ymm1     # Broadcast a0+a1
    vpand   %ymm3, %ymm1, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    # Form this vector's total before adding the preceding carry.
    vpermq  $0xff, %ymm0, %ymm1
    vpaddq  %ymm2, %ymm0, %ymm0     # Results including preceding elements
    vpaddq  %ymm2, %ymm1, %ymm2     # New carry for the next vector

    vmovdqu %ymm0, (%rdx,%rcx,8)

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvector_loop

    vmovq   %xmm2, %rax             # Total of all vectorized elements

.Ltail_test:
    cmpq    %rdi, %rcx
    jae     .Ldone

.Ltail_loop:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Ltail_loop

.Ldone:
    vzeroupper
    ret
.size prefix_sum, .-prefix_sum

.section .note.GNU-stack,"",@progbits
