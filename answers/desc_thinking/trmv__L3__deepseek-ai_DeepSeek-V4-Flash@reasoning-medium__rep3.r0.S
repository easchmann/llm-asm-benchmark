    .text
    .globl trmv
    .type trmv, @function

trmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments
    movq %rdi, %r13            # n
    movq %rsi, %r10            # L
    movq %rdx, %r11            # x
    movq %rcx, %r12            # y

    # i = 0
    xorq %r8, %r8

.Lloop_i:
    # Compare i with n
    cmpq %r13, %r8
    jge .Ldone

    # Compute row pointer: &L[i*n]
    movq %r8, %rax
    imulq %r13, %rax
    shlq $3, %rax              # *8 for double bytes
    leaq (%r10,%rax), %r9      # r9 = L + i*n*8

    # Initialize pointers and accumulators for the row
    leaq (%r9), %rsi           # L_row pointer
    leaq (%r11), %rdi          # x pointer (always from start)
    movq %r8, %r15
    incq %r15                  # r15 = i+1 = count of elements in row
    vxorpd %ymm0, %ymm0, %ymm0 # vector accumulator = 0
    vxorpd %xmm6, %xmm6, %xmm6 # scalar tail accumulator = 0
    movq %r15, %rcx            # rcx = count
    xorq %rbx, %rbx           # processed count = 0

    # If count < 16 skip unrolled loop
    cmpq $16, %rcx
    jb .Ltail

    # Unrolled by 16 (4 YMM ops per iteration)
    movq %rcx, %rax
    shrq $4, %rax              # number of 16-element blocks
    xorq %rdx, %rdx           # loop counter
.Lloop_unroll16:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdi), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmovupd 32(%rdi), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm4
    vmovupd 64(%rdi), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm4
    vmovupd 96(%rdi), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3

    addq $128, %rsi
    addq $128, %rdi
    incq %rdx
    cmpq %rax, %rdx
    jne .Lloop_unroll16

    # Combine the four vector accumulators
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

    # Update processed count
    shlq $4, %rax              # processed = 16 * blocks
    movq %rax, %rbx

.Ltail:
    # remaining = count - processed
    movq %rcx, %rax
    subq %rbx, %rax            # rax = remaining (0..15)

    # Process 4-element blocks
    movq %rax, %rdx
    shrq $2, %rdx              # number of 4-blocks
    testq %rdx, %rdx
    jz .Lscalar_tail

    xorq %rbx, %rbx            # reuse as loop counter
.Lloop_4:
    vmovupd (%rsi), %ymm4
    vmovupd (%rdi), %ymm5
    vmulpd %ymm4, %ymm5, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0
    addq $32, %rsi
    addq $32, %rdi
    incq %rbx
    cmpq %rdx, %rbx
    jne .Lloop_4

    shlq $2, %rdx
    subq %rdx, %rax            # remaining now 0..3

.Lscalar_tail:
    testq %rax, %rax
    jz .Lreduce

    # Scalar tail
    xorq %rbx, %rbx
.Lloop_scalar:
    movsd (%rsi), %xmm4
    movsd (%rdi), %xmm5
    mulsd %xmm4, %xmm5
    vaddsd %xmm5, %xmm6, %xmm6
    addq $8, %rsi
    addq $8, %rdi
    incq %rbx
    cmpq %rax, %rbx
    jne .Lloop_scalar

.Lreduce:
    # Horizontal sum of ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vunpckhpd %ymm0, %ymm0, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    # Add scalar tail sum
    vaddsd %xmm0, %xmm6, %xmm0

    # Store result to y[i]
    movsd %xmm0, (%r12,%r8,8)

    # Next i
    incq %r8
    jmp .Lloop_i

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size trmv, .-trmv
