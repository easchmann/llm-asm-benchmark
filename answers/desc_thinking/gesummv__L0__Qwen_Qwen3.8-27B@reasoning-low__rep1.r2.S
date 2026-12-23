    .globl gesummv
    .type gesummv, @function
    .section .note.GNU-stack,"",@progbits

gesummv:
    pushq  %rbx
    pushq  %rbp
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15
    subq   $16, %rsp

    # Save alpha (xmm0) and beta (xmm1)
    movsd  %xmm0, (%rsp)
    movsd  %xmm1, 8(%rsp)

    # Save arguments to callee-saved registers
    movq   %rdi, %rbp           # rbp = n
    movq   %rdx, %r12           # r12 = A
    movq   %rcx, %r13           # r13 = B
    movq   %r8,  %r14           # r14 = tmp
    movq   %r9,  %r15           # r15 = x
    movq   72(%rsp), %rbx       # rbx = y (8th arg on stack)

    xorl   %eax, %eax           # i = 0

.Louter:
    cmpq   %rax, %rbp
    jge    .Ldone

    # Compute byte offset: i * n * 8
    movq   %rax, %r10
    imulq  %rbp, %r10
    shlq   $3, %r10

    # Set up row pointers
    leaq   (%r12, %r10), %rdx   # rdx = &A[i*n]
    leaq   (%r13, %r10), %rcx   # rcx = &B[i*n]
    movq   %r15, %r9            # r9 = &x[0]

    # Zero accumulators
    vpxorq %ymm0, %ymm0, %ymm0  # tmp_acc = 0
    vpxorq %ymm1, %ymm1, %ymm1  # y_acc   = 0

    # Split n into vector part (multiple of 4) and scalar remainder
    movq   %rbp, %r11
    andq   $3, %r11             # r11 = n % 4
    movq   %rbp, %rsi
    subq   %r11, %rsi           # rsi = n - (n%4)

    # Vector loop: process 4 doubles per iteration
    testq  %rsi, %rsi
    jz     .Lscalar_rem

.Linner:
    vmovupd (%rdx), %ymm2
    vmovupd (%rcx), %ymm3
    vmovupd (%r9),  %ymm4
    vmulpd  %ymm2, %ymm4, %ymm2   # ymm2 = A_row * x
    vaddpd  %ymm0, %ymm2, %ymm0   # ymm0 += A_row * x
    vmulpd  %ymm3, %ymm4, %ymm3   # ymm3 = B_row * x
    vaddpd  %ymm1, %ymm3, %ymm1   # ymm1 += B_row * x
    addq    $32, %rdx
    addq    $32, %rcx
    addq    $32, %r9
    subq    $4,  %rsi
    jnz     .Linner

    # Scalar remainder loop
.Lscalar_rem:
    testq  %r11, %r11
    jz     .Lhsum

.Lscalar_loop:
    vmovsd  (%rdx), %xmm2
    vmovsd  (%rcx), %xmm3
    vmovsd  (%r9),  %xmm4
    vmulsd  %xmm2, %xmm4, %xmm2   # xmm2 = A[i][j] * x[j]
    vaddsd  %xmm0, %xmm2, %xmm0   # xmm0 += A[i][j] * x[j]
    vmulsd  %xmm3, %xmm4, %xmm3   # xmm3 = B[i][j] * x[j]
    vaddsd  %xmm1, %xmm3, %xmm1   # xmm1 += B[i][j] * x[j]
    addq    $8, %rdx
    addq    $8, %rcx
    addq    $8, %r9
    decq    %r11
    jnz     .Lscalar_loop

    # Horizontal sum of ymm0 -> scalar in lower 64 bits of xmm0
.Lhsum:
    vextractf128 $1, %ymm0, %xmm2   # xmm2 = upper 128 bits of ymm0
    vaddpd %xmm0, %xmm2, %xmm0      # xmm0 = [s0+s2, s1+s3, _, _]
    vshufpd $1, %xmm0, %xmm0, %xmm2 # xmm2 = [s1+s3, s0+s2, _, _]
    vaddpd %xmm0, %xmm2, %xmm0      # xmm0 = [total, total, _, _]

    # Horizontal sum of ymm1 -> scalar in lower 64 bits of xmm1
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = upper 128 bits of ymm1
    vaddpd %xmm1, %xmm2, %xmm1      # xmm1 = [s0+s2, s1+s3, _, _]
    vshufpd $1, %xmm1, %xmm1, %xmm2 # xmm2 = [s1+s3, s0+s2, _, _]
    vaddpd %xmm1, %xmm2, %xmm1      # xmm1 = [total, total, _, _]

    # y[i] = alpha * tmp_sum + beta * y_sum
    vmovsd   (%rsp), %xmm2
    vmulsd   %xmm0, %xmm2, %xmm2    # xmm2 = alpha * tmp_sum
    vmovsd   8(%rsp), %xmm3
    vmulsd   %xmm1, %xmm3, %xmm3    # xmm3 = beta * y_sum
    vaddsd   %xmm2, %xmm3, %xmm2    # xmm2 = alpha*tmp_sum + beta*y_sum

    # Store result
    movsd    %xmm2, (%rbx, %rax, 8)

    incq     %rax
    jmp      .Louter

.Ldone:
    vzeroupper
    addq   $16, %rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbp
    popq   %rbx
    ret

    .size gesummv, .-gesummv
