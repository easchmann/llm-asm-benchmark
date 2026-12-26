    .globl gemm
    .type gemm, @function
    .text

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r10
    pushq   %r11
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save all parameters
    movq    %rdi, -8(%rbp)        # ni
    movq    %rsi, -16(%rbp)       # nj
    movq    %rdx, -24(%rbp)       # nk
    movsd   %xmm0, -32(%rbp)      # alpha
    movsd   %xmm1, -40(%rbp)      # beta
    movq    %rcx, -48(%rbp)       # C
    movq    %r8,  -56(%rbp)       # A
    movq    %r9,  -64(%rbp)       # B

    # i = 0
    xorq    %rax, %rax

.Li_loop:
    movq    -8(%rbp), %rcx
    cmpq    %rax, %rcx
    jge     .Ldone

    # r10 = &A[i * nk]  (A row i, column 0)
    movq    -24(%rbp), %rcx
    imulq   %rax, %rcx
    movq    -56(%rbp), %rdx
    leaq    (%rdx, %rcx, 8), %r10

    # r14 = &C[i * nj]  (C row i, column 0)
    movq    -16(%rbp), %rcx
    imulq   %rax, %rcx
    movq    -48(%rbp), %rdx
    leaq    (%rdx, %rcx, 8), %r14

    # j = 0
    xorq    %rbx, %rbx

.Lj_loop:
    movq    -16(%rbp), %rcx
    cmpq    %rbx, %rcx
    jge     .Lnext_i

    # r8 = nj (B stride), r9 = nk (inner loop bound)
    movq    -16(%rbp), %r8
    movq    -24(%rbp), %r9

    # r11 = &B[0][j] = B_base + j*8
    movq    -64(%rbp), %rdx
    leaq    (%rdx, %rbx, 8), %r11

    # r12 = &C[i][j] = r14 + j*8
    leaq    (%r14, %rbx, 8), %r12

    # Inner loop: acc = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    movq    %r10, %r13            # r13 = A pointer, starts at &A[i][0]
    xorpd   %xmm0, %xmm0          # acc = 0.0
    xorq    %r15, %r15            # k = 0

.Lk_loop:
    movsd   (%r13), %xmm1         # A[i][k]
    movsd   (%r11), %xmm2         # B[k][j]
    mulsd   %xmm2, %xmm1          # A[i][k] * B[k][j]
    addsd   %xmm1, %xmm0          # acc += product
    addq    $8, %r13              # advance A pointer
    leaq    (%r11, %r8, 8), %r11  # advance B pointer by nj*8
    incq    %r15
    cmpq    %r9, %r15
    jne     .Lk_loop

    # C[i][j] = alpha * acc + beta * C[i][j]
    movsd   (%r12), %xmm1         # C[i][j]
    movsd   -40(%rbp), %xmm2      # beta
    mulsd   %xmm2, %xmm1          # beta * C[i][j]
    movsd   -32(%rbp), %xmm2      # alpha
    mulsd   %xmm2, %xmm0          # alpha * acc
    addsd   %xmm1, %xmm0          # alpha*acc + beta*C
    movsd   %xmm0, (%r12)         # store result

    incq    %rbx
    jmp     .Lj_loop

.Lnext_i:
    incq    %rax
    jmp     .Li_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, . - gemm
