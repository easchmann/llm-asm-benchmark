    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp           # align stack to 16 bytes

    # Parameters:
    # rdi = m
    # rsi = n
    # xmm0 = alpha
    # rdx = A
    # rcx = B

    # Save parameters to callee-saved registers
    movq    %rdi, %r12         # m
    movq    %rsi, %r13         # n
    movq    %rdx, %r14         # A
    movq    %rcx, %r15         # B
    vmovsd  %xmm0, -16(%rbp)   # alpha (at a stable location)

    # If m <= 1, nothing to do
    cmpq    $1, %r12
    jle     .Ldone

    # Main loop over rows i = 0 .. m-1
    xorq    %rbx, %rbx         # i = 0 (use rbx as loop variable)
.Lrow_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # Process n columns in chunks of 4
    movq    %r13, %rax
    xorq    %rdx, %rdx
    movq    %rax, %rcx
    shrq    $2, %rcx           # n4 = n/4
    movq    %rcx, %r10         # block count
    shlq    $2, %rcx
    subq    %rcx, %rax         # n_rem = n % 4
    movq    %rax, %r11

    # Process full blocks of 4 columns
    xorq    %r9, %r9           # b = 0
.Lblock_loop:
    cmpq    %r10, %r9
    jge     .Lblock_done

    # Column offset: j = 4*b
    movq    %r9, %r8
    shlq    $2, %r8

    # Initialize accumulator ymm0 = 0
    vxorpd  %ymm0, %ymm0, %ymm0

    # Process k = i+1 .. m-1
    movq    %rbx, %rax
    incq    %rax
.Lk_loop_block:
    cmpq    %r12, %rax
    jge     .Lk_done_block

    # A[k][i] = A[k*m + i]
    movq    %rax, %rcx
    imulq   %r12, %rcx
    addq    %rbx, %rcx
    leaq    (%r14,%rcx,8), %rdi
    vmovsd  (%rdi), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # B[k][j..j+3]
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r8, %rcx
    leaq    (%r15,%rcx,8), %rsi
    vmovupd (%rsi), %ymm2

    # ymm0 += a * B[k][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm0

    incq    %rax
    jmp     .Lk_loop_block
.Lk_done_block:

    # Add original B[i][j..j+3]
    movq    %rbx, %rcx
    imulq   %r13, %rcx
    addq    %r8, %rcx
    leaq    (%r15,%rcx,8), %rsi
    vmovupd (%rsi), %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    # Multiply by alpha
    vmovsd  -16(%rbp), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0

    # Store result
    vmovupd %ymm0, (%rsi)

    incq    %r9
    jmp     .Lblock_loop
.Lblock_done:

    # Process remainder columns (scalars)
    testq   %r11, %r11
    jz      .Lrem_done

    movq    %r13, %rax
    subq    %r11, %rax
    movq    %rax, %r8          # j = n - rem

.Lrem_loop:
    # Initialize sum = 0.0
    xorpd   %xmm0, %xmm0

    movq    %rbx, %rax
    incq    %rax               # k = i+1
.Lk_loop_rem:
    cmpq    %r12, %rax
    jge     .Lk_done_rem

    # A[k][i]
    movq    %rax, %rcx
    imulq   %r12, %rcx
    addq    %rbx, %rcx
    leaq    (%r14,%rcx,8), %rdi
    vmovsd  (%rdi), %xmm1

    # B[k][j]
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %r8, %rcx
    leaq    (%r15,%rcx,8), %rsi
    vmovsd  (%rsi), %xmm2

    # sum += a * B[k][j]
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    jmp     .Lk_loop_rem
.Lk_done_rem:

    # Add original B[i][j]
    movq    %rbx, %rcx
    imulq   %r13, %rcx
    addq    %r8, %rcx
    leaq    (%r15,%rcx,8), %rsi
    vmovsd  (%rsi), %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    # Multiply by alpha
    vmovsd  -16(%rbp), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0

    # Store back
    vmovsd  %xmm0, (%rsi)

    incq    %r8
    decq    %r11
    testq   %r11, %r11
    jnz     .Lrem_loop

.Lrem_done:

    # Next i
    incq    %rbx
    jmp     .Lrow_loop

.Ldone:
    addq    $8, %rsp           # restore stack
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmm, .-trmm
