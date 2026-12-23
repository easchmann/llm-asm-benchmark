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
    cmpq %r13, %r8
    jge .Ldone

    # Row pointer: L + i*n*8
    movq %r8, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%r10,%rax), %r9

    # Start of row and x
    leaq (%r9), %rsi           # L_row
    leaq (%r11), %rdi          # x[0]
    movq %r8, %r15
    incq %r15                  # r15 = i+1 = row length
    movq %r15, %rcx            # count for this row

    # Accumulators
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    vxorpd %xmm6, %xmm6, %xmm6

    movq %rcx, %rbx            # processed count = 0
    xorq %rbx, %rbx

    # If count < 16, skip unrolled loop
    cmpq $16, %rcx
    jb .Ltail

    # 16-element unrolled loop (4 YMM accumulators)
    movq %rcx, %rax
    shrq $4, %rax              # number of 16-element blocks
    xorq %rdx, %rdx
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

    # Combine accumulators
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

    # Update processed count
    shlq $4, %rax
    movq %rax, %rbx

.Ltail:
    # remaining = count - processed
    movq %rcx, %rax
    subq %rbx, %rax

    # 4-element blocks
    movq %rax, %rdx
    shrq $2, %rdx
    testq %rdx, %rdx
    jz .Lscalar_tail

    xorq %rbx, %rbx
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
    subq %rdx, %rax            # scalar tail count

.Lscalar_tail:
    testq %rax, %rax
    jz .Lreduce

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

    # Store result
    movsd %xmm0, (%r12,%r8,8)

    incq %r8
    jmp .Lloop_i

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size trmv, .-trmv
