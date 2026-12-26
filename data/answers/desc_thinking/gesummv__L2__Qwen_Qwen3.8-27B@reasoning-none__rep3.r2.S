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
    movapd  %xmm0, %xmm2       # xmm2 = alpha
    movapd  %xmm1, %xmm3       # xmm3 = beta

    testq   %r15, %r15
    je      .Lret

    # n is at least 1 per the problem statement.

    # Outer loop: for i in 0..n-1
    # We use a counter for the row index.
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
    xorq    %rcx, %rcx         # rcx = j (element index, 0..n-1)

    # Compute base offsets: A[i*n], B[i*n]
    # We'll use rdx and r8 as temporary row pointers, but let's be careful.
    # Actually, let's just compute index = i*n + j on the fly, or use pointers.
    # Using pointers is faster. Let's compute the start of row i.

    # A_row_start = A + i * n
    # B_row_start = B + i * n
    movq    %r15, %rdx         # rdx = n
    imulq   %rax, %rdx         # rdx = i * n
    leaq    (,%rdx,8), %r8     # r8 = 8 * i * n
    addq    %r14, %r8          # r8 = A + i*n (pointer to A[i][0])

    movq    %r15, %r9          # r9 = n  (note: r9 was x, but we saved it in r10)
    imulq   %rax, %r9          # r9 = i * n
    leaq    (,%r9,8), %rcx     # rcx = 8 * i * n
    addq    %r13, %rcx         # rcx = B + i*n (pointer to B[i][0])

    # Now r8 points to A[i][0], rcx points to B[i][0]
    # x is at r10

.Lcol_loop:
    # Load A[i][j]
    movsd   (%r8), %xmm6       # xmm6 = A[i][j]
    # Load x[j]
    movsd   (%r10, %rax, 0), %xmm7  # Wait, this is wrong. We need x[j], not x[i].
    # Let me fix the inner loop indexing.

    # Actually, let me restructure. I'll use a different approach for the inner loop.
    # Let me use rsi as the j counter and compute offsets.

    # Reset and use a cleaner approach
    jmp .Linner_start

.Linner_start:
    # r8 = pointer to current A[i][j]
    # rcx = pointer to current B[i][j]
    # r10 = pointer to x
    # rax = i, rcx was reused... this is getting messy.

    # Let me rewrite this more carefully.
.Lrow_loop2:
    xorps   %xmm4, %xmm4       # ax = 0
    xorps   %xmm5, %xmm5       # bx = 0

    # j = 0
    xorq    %rsi, %rsi         # rsi = j

    # Compute row start pointers once
    # A_row = A + i * n
    # B_row = B + i * n
    movq    %r15, %rdx         # n
    imulq   %rax, %rdx         # i * n
    leaq    (,%rdx,8), %rdx    # 8 * i * n
    addq    %r14, %rdx         # A_row = rdx

    movq    %r15, %rdx         # n
    imulq   %rax, %rdx         # i * n
    leaq    (,%rdx,8), %rdx    # 8 * i * n
    addq    %r13, %rdx         # B_row = rdx -- wait, I'm overwriting rdx

    # Let me use different registers
    # A_row in r13? No, r13 is B.
    # Let me use %r8 for A_row, %r9 for B_row (r9 is x, saved in r10)

    # Recompute properly:
    # A_row = A + i*n
    movq    %r15, %r8
    imulq   %rax, %r8
    leaq    (,%r8,8), %r8
    addq    %r14, %r8          # r8 = A[i]

    # B_row = B + i*n
    movq    %r15, %r9
    imulq   %rax, %r9
    leaq    (,%r9,8), %r9
    addq    %r13, %r9          # r9 = B[i]

    xorq    %rsi, %rsi         # j = 0

.Lcol_loop2:
    # j < n?
    cmpq    %r15, %rsi
    jge     .Lrow_done2

    # Load A[i][j]
    movsd   (%r8, %rsi, 8), %xmm6
    # Load B[i][j]
    movsd   (%r9, %rsi, 8), %xmm7
    # Load x[j]
    movsd   (%r10, %rsi, 8), %xmm0  # use xmm0 temporarily, it holds alpha but we saved it

    # ax += A[i][j] * x[j]
    vmulsd  %xmm0, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4

    # bx += B[i][j] * x[j]
    vmulsd  %xmm0, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5

    incq    %rsi
    jmp     .Lcol_loop2

.Lrow_done2:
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
    jl      .Lrow_loop2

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
