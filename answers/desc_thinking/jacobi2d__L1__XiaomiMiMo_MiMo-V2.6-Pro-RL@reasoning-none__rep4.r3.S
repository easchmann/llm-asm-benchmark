    .text
    .globl jacobi2d
    .type  jacobi2d, @function
jacobi2d:
    # System V calling convention:
    #   rdi = tsteps
    #   rsi = n
    #   rdx = A
    #   rcx = B

    test  %rdi, %rdi
    jle   .Ldone
    cmp   $3, %rsi
    jl    .Ldone

    mov   %rsi, %r8
    shl   $3, %r8          # r8 = n * 8 (row byte stride)

    lea   -2(%rsi), %r9    # r9 = n - 2 (number of interior rows)
    lea   -2(%rsi), %r10   # r10 = n - 2 (last valid interior column index)

    .p2align 4
.Ltsteps:
    # Sweep 1: B <- 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    xor   %r11, %r11       # r11 = i counter (0..r9-1), row index i = r11 + 1
.LrowB:
    imul  %r8, %r11, %r12
    add   %rdx, %r12       # r12 = &A[i-1][0] = A + (i-1)*r8, i-1 = r11

    lea   (%r12,%r8), %r13     # r13 = &A[i][0]
    lea   (%r12,%r8,2), %r14   # r14 = &A[i+1][0]

    imul  %r8, %r11, %r15
    add   %rcx, %r15
    add   %r8, %r15            # r15 = &B[i][0] = B + (r11+1)*r8

    mov   $1, %rax              # rax = j
    jmp   .LcolBtest
    .p2align 4
.LcolB:
    movsd (%r13,%rbp), %xmm0         # A[i][j]
    addsd -8(%r13,%rbp), %xmm0       # + A[i][j-1]
    addsd 8(%r13,%rbp), %xmm0        # + A[i][j+1]
    addsd (%r14,%rbp), %xmm0         # + A[i+1][j]
    addsd (%r12,%rbp), %xmm0         # + A[i-1][j]
    mulsd .LCfive(%rip), %xmm0       # * 0.2
    movsd %xmm0, (%r15,%rbp)         # B[i][j] = ...

    inc   %rax
.LcolBtest:
    lea   0(,%rax,8), %rbp
    cmp   %r10, %rax
    jle   .LcolB

    inc   %r11
    cmp   %r9, %r11
    jl    .LrowB

    # Sweep 2: A <- 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    xor   %r11, %r11       # i counter
.LrowA:
    imul  %r8, %r11, %r12
    add   %rcx, %r12       # r12 = &B[i-1][0] = B + (i-1)*r8

    lea   (%r12,%r8), %r13     # r13 = &B[i][0]
    lea   (%r12,%r8,2), %r14   # r14 = &B[i+1][0]

    imul  %r8, %r11, %r15
    add   %rdx, %r15
    add   %r8, %r15            # r15 = &A[i][0] = A + (r11+1)*r8

    mov   $1, %rax              # rax = j
    jmp   .LcolAtest
    .p2align 4
.LcolA:
    movsd (%r13,%rbp), %xmm0         # B[i][j]
    addsd -8(%r13,%rbp), %xmm0       # + B[i][j-1]
    addsd 8(%r13,%rbp), %xmm0        # + B[i][j+1]
    addsd (%r14,%rbp), %xmm0         # + B[i+1][j]
    addsd (%r12,%rbp), %xmm0         # + B[i-1][j]
    mulsd .LCfive(%rip), %xmm0       # * 0.2
    movsd %xmm0, (%r15,%rbp)         # A[i][j] = ...

    inc   %rax
.LcolAtest:
    lea   0(,%rax,8), %rbp
    cmp   %r10, %rax
    jle   .LcolA

    inc   %r11
    cmp   %r9, %r11
    jl    .LrowA

    dec   %rdi
    jg    .Ltsteps

.Ldone:
    ret

    .section .rodata
    .align 8
.LCfive:
    .double 0.2
