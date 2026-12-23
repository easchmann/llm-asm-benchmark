    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    movq    %rdi, %rbx      # rbx = n
    testq   %rbx, %rbx
    jle     .Lret

    xorq    %r12, %r12      # r12 = i (row index)

.Lrow:
    cmpq    %rbx, %r12
    je      .Ldone

    # Row offset in bytes = i * n * 8
    movq    %r12, %rax
    imulq   %rbx, %rax
    shlq    $3, %rax

    lea     (%rsi, %rax, 1), %r13   # r13 = &A[i][0]
    lea     (%rdx, %rax, 1), %r14   # r14 = &B[i][0]
    movq    %r8, %r15               # r15 = x pointer (current column)

    # Accumulators
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    # Vector part: process 4 doubles at a time
    movq    %rbx, %rax
    andq    $-4, %rax
    testq   %rax, %rax
    jle     .Lscalar

    movq    %rax, %r11          # r11 = number of 4-element groups
    shrq    $2, %r11

.Lvec:
    vmovupd (%r15), %ymm4
    vmovupd (%r13), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm2
    vmovupd (%r14), %ymm5
    vfmadd231pd %ymm4, %ymm5, %ymm3
    addq    $32, %r15
    addq    $32, %r13
    addq    $32, %r14
    decq    %r11
    jne     .Lvec

    # Reduce ymm2 (4 doubles -> 1)
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm5
    vaddpd  %xmm5, %xmm2, %xmm2

    # Reduce ymm3 (4 doubles -> 1)
    vextractf128 $1, %ymm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm5
    vaddpd  %xmm5, %xmm3, %xmm3

.Lscalar:
    # Process remaining columns (n % 4)
    movq    %rbx, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .Lstore

.Lscalar_loop:
    movsd   (%r15), %xmm4       # x[j]
    movsd   (%r13), %xmm5       # A[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5 # A[i][j] * x[j]
    vaddsd  %xmm5, %xmm2, %xmm2 # tmp_acc += ...

    movsd   (%r14), %xmm5       # B[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5 # B[i][j] * x[j]
    vaddsd  %xmm5, %xmm3, %xmm3 # y_acc += ...

    addq    $8, %r15
    addq    $8, %r13
    addq    $8, %r14
    decq    %rax
    jne     .Lscalar_loop

.Lstore:
    # tmp[i] = A-sum
    # y[i] = alpha * A-sum + beta * B-sum
    movq    %r12, %rax
    shlq    $3, %rax

    movsd   %xmm2, (%rcx, %rax, 1)

    vmulsd  %xmm0, %xmm2, %xmm4   # alpha * A-sum
    vmulsd  %xmm1, %xmm3, %xmm5   # beta * B-sum
    vaddsd  %xmm4, %xmm5, %xmm4   # alpha*A-sum + beta*B-sum
    movsd   %xmm4, (%r9, %rax, 1) # y[i] = ...

    incq    %r12
    jmp     .Lrow

.Ldone:
    vzeroupper
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Lret:
    vzeroupper
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
