    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    # Args:
    #   %rdi = n
    #   %rsi = alpha (pointer to double? No, in System V, doubles are passed in xmm registers)
    #   Wait, System V x86-64 ABI:
    #   Integer/pointer args in RDI, RSI, RDX, RCX, R8, R9
    #   Floating point args in XMM0, XMM1, XMM2, XMM3, XMM4, XMM5, XMM6, XMM7
    #
    # Function: void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
    #
    # Arg 1: n (long)          -> RDI
    # Arg 2: alpha (double)    -> XMM0
    # Arg 3: beta (double)     -> XMM1
    # Arg 4: A (pointer)       -> RDX
    # Arg 5: B (pointer)       -> RCX
    # Arg 6: tmp (pointer)     -> R8
    # Arg 7: x (pointer)       -> R9
    # Arg 8: y (pointer)       -> [RSP+8]

    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Stack layout after 7 pushes (56 bytes):
    # [rsp+56+8]  = y  -> [rsp+64]

    movq    64(%rsp), %r12     # y
    movq    %r9,  %r10         # x
    movq    %r8,  %r11         # tmp
    movq    %rcx, %r13         # B
    movq    %rdx, %r14         # A
    movq    %rdi, %r15         # n

    # alpha is in XMM0, beta in XMM1
    movapd  %xmm0, %xmm2       # save alpha to xmm2
    movapd  %xmm1, %xmm3       # save beta to xmm3

    testq   %r15, %r15
    je      .Lret

    # Compute n*8 for pointer advancement (bytes)
    leaq    0(%r15, %r15, 1), %rax   # rax = n
    shlq    $3, %rax                  # rax = 8*n

    # Row pointer for A
    movq    %r14, %rcx       # a_ptr
    # Row pointer for B
    movq    %r13, %rdx       # b_ptr

    # Row index (for indexing tmp and y)
    xorq    %r8, %r8         # i = 0 (offset in bytes, will multiply by 8)

.Lrow_loop:
    # Compute ax = dot(A_row, x), bx = dot(B_row, x)
    # We will use scalar operations for simplicity and correctness,
    # though AVX2 could be used for vectorization.
    # Given the constraints and potential for small n, scalar is safe.
    
    movapd  %xmm0, %xmm5     # ax = 0 (xmm0 is 0 from movapd 0? No, xmm0 holds alpha)
    # Need to zero out accumulators.
    movapd  %xmm0, %xmm0     # This is wrong. Let's use xorps or movapd with zero.
    # Better: 
    xorps   %xmm5, %xmm5     # ax = 0
    xorps   %xmm6, %xmm6     # bx = 0

    movq    %r15, %rsi       # j = 0 (element index)
.Lcol_loop:
    cmpq    %r15, %rsi
    jge     .Lrow_done

    # Load A[i][j]
    movsd   (%r14, %rsi, 8), %xmm7    # A[i][j]
    # Load x[j]
    movsd   (%r10, %rsi, 8), %xmm8    # x[j]
    
    # ax += A[i][j] * x[j]
    vmulsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5

    # Load B[i][j]
    movsd   (%r13, %rsi, 8), %xmm7    # B[i][j]
    # x[j] is still in xmm8
    
    # bx += B[i][j] * x[j]
    vmulsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6

    incq    %rsi
    jmp     .Lcol_loop

.Lrow_done:
    # tmp[i] = ax
    movsd   %xmm5, (%r11, %r8, 8)
    
    # y[i] = alpha * ax + beta * bx
    vmulsd  %xmm2, %xmm5, %xmm7    # alpha * ax
    vmulsd  %xmm3, %xmm6, %xmm8    # beta * bx
    vaddsd  %xmm8, %xmm7, %xmm7    # alpha*ax + beta*bx
    movsd   %xmm7, (%r12, %r8, 8)  # y[i] = ...

    # Advance to next row
    addq    $8, %r8               # i++ (offset in bytes)
    addq    %rax, %r14            # a_ptr += 8*n
    addq    %rax, %r13            # b_ptr += 8*n

    # Check if we're done: i < n
    # r8 is byte offset, so i = r8/8. We can compare r8 < r15*8
    # r15*8 is in rax
    cmpq    %rax, %r8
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
