    .globl gesummv
    .type gesummv, @function

gesummv:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11

    # After 7 pushes (56 bytes), original stack args shift:
    # x is at [rsp+64], y is at [rsp+72]

    movq    %rdi, %r12           # r12 = n
    movq    64(%rsp), %r13       # r13 = x
    movq    72(%rsp), %r14       # r14 = y
    movsd   %rsi, %xmm0          # xmm0 = alpha
    movsd   %rdx, %xmm1          # xmm1 = beta

    # row_bytes = n * 8
    movq    %r12, %r10
    salq    $3, %r10

    movq    %rcx, %r15           # r15 = A (row pointer, advancing)
    movq    %r8,  %r11           # r11 = B (row pointer, advancing)

    xorl    %eax, %eax           # i = 0
.Lrow_loop:
    cmpq    %rax, %r12
    je      .Ldone

    # Zero accumulators for this row
    xorps   %xmm2, %xmm2         # accA = 0
    xorps   %xmm3, %xmm3         # accB = 0

    movq    %r15, %rcx           # rcx = &A[i][0]
    movq    %r11, %rdx           # rdx = &B[i][0]
    movq    %r13, %rbx           # rbx = &x[0]
    movq    %r12, %r9            # r9  = n (column count)

.Linner_loop:
    testq   %r9, %r9
    je      .Linner_done

    movsd   (%rcx), %xmm4        # A[i][j]
    movsd   (%rdx), %xmm5        # B[i][j]
    movsd   (%rbx), %xmm6        # x[j]

    mulsd   %xmm6, %xmm4         # A[i][j] * x[j]
    mulsd   %xmm6, %xmm5         # B[i][j] * x[j]

    addsd   %xmm4, %xmm2         # accA += A[i][j]*x[j]
    addsd   %xmm5, %xmm3         # accB += B[i][j]*x[j]

    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rbx
    decq    %r9
    jmp     .Linner_loop
.Linner_done:

    # y[i] = alpha * accA + beta * accB
    mulsd   %xmm0, %xmm2         # alpha * accA
    mulsd   %xmm1, %xmm3         # beta  * accB
    addsd   %xmm3, %xmm2         # sum

    movsd   %xmm2, (%r14)        # store y[i]

    # Advance to next row
    addq    $8, %r14             # y    += 8
    addq    %r10, %r15           # A    += row_bytes
    addq    %r10, %r11           # B    += row_bytes

    incq    %rax
    jmp     .Lrow_loop
.Ldone:
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
