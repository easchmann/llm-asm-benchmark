.globl gesummv
    .text

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# rdi = n, xmm0 = alpha, xmm1 = beta,
# rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

gesummv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp                    # Align stack and save alpha/beta

    # Save alpha and beta on stack
    vmovsd  %xmm0, -8(%rbp)              # alpha
    vmovsd  %xmm1, -16(%rbp)             # beta

    movq    %rdi, %r15                   # n
    movq    %rsi, %r12                   # A
    movq    %rdx, %r13                   # B
    movq    %rcx, %r14                   # tmp
    movq    %r8, %rbx                    # x
    movq    %r9, %r10                    # y

    # Zero out tmp array
    xorq    %rax, %rax                   # Use 64-bit zero
.Lzero_loop:
    cmpq    %rax, %r15
    jle     .Lzero_done
    vxorps  %xmm2, %xmm2, %xmm2
    vmovsd  %xmm2, (%r14,%rax,8)
    incq    %rax
    jmp     .Lzero_loop
.Lzero_done:

    # Compute tmp = B * x
    xorq    %r11, %r11                   # i = 0 (64-bit)
.Louter_B:
    cmpq    %r11, %r15
    jge     .Lend_outer_B

    vxorpd  %xmm2, %xmm2, %xmm2          # sum = 0.0
    xorq    %rcx, %rcx                   # j = 0 (64-bit)

.Linner_B:
    cmpq    %rcx, %r15
    jge     .Lend_inner_B

    # addr = B[i*n + j]
    movq    %r11, %rax
    imulq   %r15, %rax
    addq    %rcx, %rax
    vmovsd  (%r13,%rax,8), %xmm3         # B[i][j]
    vmovsd  (%rbx,%rcx,8), %xmm4         # x[j]
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rcx
    jmp     .Linner_B
.Lend_inner_B:

    # tmp[i] = sum
    vmovsd  %xmm2, (%r14,%r11,8)

    incq    %r11
    jmp     .Louter_B
.Lend_outer_B:

    # Now compute y = alpha * (A*x) + beta * tmp
    xorq    %r11, %r11                   # i = 0 (64-bit)
.Louter_A:
    cmpq    %r11, %r15
    jge     .Lend_outer_A

    vxorpd  %xmm2, %xmm2, %xmm2          # sumA = 0.0
    xorq    %rcx, %rcx                   # j = 0 (64-bit)

.Linner_A:
    cmpq    %rcx, %r15
    jge     .Lend_inner_A

    # addr = A[i*n + j]
    movq    %r11, %rax
    imulq   %r15, %rax
    addq    %rcx, %rax
    vmovsd  (%r12,%rax,8), %xmm3         # A[i][j]
    vmovsd  (%rbx,%rcx,8), %xmm4         # x[j]
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rcx
    jmp     .Linner_A
.Lend_inner_A:

    # result = alpha * sumA + beta * tmp[i]
    vmovsd  -8(%rbp), %xmm5              # alpha
    vmulsd  %xmm2, %xmm5, %xmm2          # alpha * sumA
    vmovsd  -16(%rbp), %xmm6             # beta
    vmovsd  (%r14,%r11,8), %xmm3         # tmp[i]
    vmulsd  %xmm3, %xmm6, %xmm3          # beta * tmp[i]
    vaddsd  %xmm3, %xmm2, %xmm2          # y[i] = alpha*sumA + beta*tmp[i]

    vmovsd  %xmm2, (%r10,%r11,8)

    incq    %r11
    jmp     .Louter_A
.Lend_outer_A:

    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
