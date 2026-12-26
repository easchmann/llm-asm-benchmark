    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # rdi = n (long)
    # rsi = a (const unsigned long*)
    # rdx = counts (long*)

    # Save n in r12
    movq %rdi, %r12

    # Compute vector_count = n / 4, remainder = n & 3
    movq %r12, %rax
    shrq $2, %rax          # rax = n / 4
    movq %r12, %rbx
    andq $3, %rbx          # rbx = n % 4

    # If vector_count == 0, skip vector loop
    testq %rax, %rax
    jz .L_tail_setup

    # Main vector loop: process 4 elements per iteration
    xorl %ecx, %ecx        # loop counter (i)
    movq %rsi, %r8         # ptr to a current
    movq %rdx, %r9         # ptr to counts current

    # AVX2 constants for popcount
    vmovdqa .Lmask1(%rip), %ymm4   # 0x5555555555555555
    vmovdqa .Lmask2(%rip), %ymm5   # 0x3333333333333333
    vmovdqa .Lmask3(%rip), %ymm6   # 0x0f0f0f0f0f0f0f0f

.Lvector_loop:
    # Load 4 uint64_t
    vmovdqu (%r8), %ymm0

    # Popcount per 64-bit lane
    vpsrlq $1, %ymm0, %ymm1
    vpand  %ymm4, %ymm1, %ymm1
    vpsubq %ymm1, %ymm0, %ymm0

    vpsrlq $2, %ymm0, %ymm1
    vpand  %ymm5, %ymm0, %ymm0
    vpand  %ymm5, %ymm1, %ymm1
    vpaddq %ymm0, %ymm1, %ymm0

    vpsrlq $4, %ymm0, %ymm1
    vpand  %ymm6, %ymm0, %ymm0
    vpand  %ymm6, %ymm1, %ymm1
    vpaddq %ymm0, %ymm1, %ymm0

    # Now each 64-bit lane has popcount in 8-bit groups.
    # Use vpsadbw to sum bytes within each 64-bit lane.
    vpxor  %ymm2, %ymm2, %ymm2
    vpsadbw %ymm2, %ymm0, %ymm0   # 4 x 64-bit popcounts

    # Store counts
    vmovdqu %ymm0, (%r9)

    # Advance pointers
    addq $32, %r8
    addq $32, %r9

    incq %rcx
    cmpq %rax, %rcx
    jne .Lvector_loop

    # After vector loop, skip tail setup if remainder is 0
    testq %rbx, %rbx
    jz .Ldone

.L_tail_setup:
    # rbx != 0: handle tail scalar
    # Compute start pointers for remaining elements
    movq %r12, %r10
    shrq $2, %r10
    shlq $5, %r10          # offset = vector_count * 32
    leaq (%rsi,%r10), %r8   # a + offset
    leaq (%rdx,%r10), %r9   # counts + offset

    xorl %ecx, %ecx        # loop counter for tail
.Ltail_loop:
    cmpq %rbx, %rcx
    jge .Ldone

    movq (%r8), %r11
    popcnt %r11, %r11
    movq %r11, (%r9)

    addq $8, %r8
    addq $8, %r9
    incq %rcx
    jmp .Ltail_loop

.Ldone:
    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.Lpopcount_end:
    .size popcount, .Lpopcount_end - popcount

    .section .rodata
    .align 32
.Lmask1:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
.Lmask2:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
.Lmask3:
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
