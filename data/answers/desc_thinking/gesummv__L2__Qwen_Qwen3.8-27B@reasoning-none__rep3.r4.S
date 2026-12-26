    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    # System V x86-64 ABI:
    # Arg 1: n (long)          -> RDI
    # Arg 2: alpha (double)    -> XMM0
    # Arg 3: beta (double)     -> XMM1
    # Arg 4: A (pointer)       -> RDX
    # Arg 5: B (pointer)       -> RCX
    # Arg 6: tmp (pointer)     -> R8
    # Arg 7: x (pointer)       -> R9
    # Arg 8: y (pointer)       -> stack [RSP+8]

    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Stack layout after 7 pushes (56 bytes):
    # y is at [rsp + 8 + 56] = [rsp + 64]

    movq    64(%rsp), %r12     # r12 = y
    movq    %r9,  %r10         # r10 = x
    movq    %r8,  %r11         # r11 = tmp
    movq    %rcx, %r13         # r13 = B
    movq    %rdx, %r14         # r14 = A
    movq    %rdi, %r15         # r15 = n

    # Save alpha and beta (they are in xmm0 and xmm1)
    movsd   %xmm0, 72(%rsp)    # save alpha at rsp+72
    movsd   %xmm1, 80(%rsp)    # save beta at rsp+80

    testq   %r15, %r15
    je      .Lret

    # n is at least 1 per the problem statement.

    # Outer loop: for i in 0..n-1
    xorq    %rax, %rax         # rax = i (element index, 0..n-1)

.Lrow_loop:
    # For each row i, compute:
    #   tmp[i] = dot(A[i], x)
    #   bx     = dot(B[i], x)
    #   y[i]   = alpha * tmp[i] + beta * bx

    # Initialize accumulators
    xorps   %xmm4, %xmm4       # ax = 0.0
    xorps   %xmm5, %xmm5       # bx = 0.0

    # Inner loop: for j in 0..n-1
    xorq    %rsi, %rsi         # rsi = j (element index, 0..n-1)

    # Compute base offsets: A[i*n], B[i*n]
    # A_row_start = A + i * n * 8
    # B_row_start = B + i * n * 8
    movq    %r15, %rdx         # rdx = n
    imulq   %rax, %rdx         # rdx = i * n
    leaq    (,%rdx,8), %r8     # r8 = 8 * i * n
    addq    %r14, %r8          # r8 = A + i*n (pointer to A[i][0])

    movq    %r15, %rdx         # rdx = n
    imulq   %rax, %rdx         # rdx = i * n
    leaq    (,%rdx,8), %rdx    # rdx = 8 * i * n
    addq    %r13, %rdx         # rdx = B + i*n (pointer to B[i][0])

    # Now r8 points to A[i][0], rdx points to B[i][0]
    # x is at r10

.Lcol_loop:
    # j < n?
    cmpq    %r15, %rsi
    jge     .Lrow_done

    # Load A[i][j]
    movsd   (%r8, %rsi, 8), %xmm6       # xmm6 = A[i][j]
    # Load B[i][j]
    movsd   (%rdx, %rsi, 8), %xmm7      # xmm7 = B[i][j]
    # Load x[j]
    movsd   (%r10, %rsi, 8), %xmm0      # xmm0 = x[j]

    # ax += A[i][j] * x[j]
    vmulsd  %xmm0, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4

    # bx += B[i][j] * x[j]
    vmulsd  %xmm0, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5

    incq    %rsi
    jmp     .Lcol_loop

.Lrow_done:
    # Load alpha and beta from stack
    movsd   72(%rsp), %xmm2   # alpha
    movsd   80(%rsp), %xmm3   # beta

    # tmp[i] = ax
    movsd   %xmm4, (%r11, %rax, 8)

    # y[i] = alpha * ax + beta * bx
    vmulsd  %xmm2, %xmm4, %xmm6   # alpha * ax
    vmulsd  %xmm3, %xmm5, %xmm7   # beta * bx
    vaddsd  %xmm7, %xmm6, %xmm6   # alpha*ax + beta*bx
    movsd   %xmm6, (%r12, %rax, 8) # y[i] = ...

    # Next row
    incq    %rax
    cmpq    %r15, %rax
    jl      .Lrow_loop

.Lret:
    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size gesummv, .-gesummv
