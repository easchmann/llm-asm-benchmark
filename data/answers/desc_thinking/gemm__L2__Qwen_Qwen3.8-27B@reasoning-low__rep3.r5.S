    .globl gemm
    .type gemm, @function
    .text

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $112, %rsp

    # Save callee-saved registers (rbx, r12-r15)
    movq    %rbx, 8(%rsp)
    movq    %r12, 16(%rsp)
    movq    %r13, 24(%rsp)
    movq    %r14, 32(%rsp)
    movq    %r15, 40(%rsp)

    # Store parameters in local area (no overlap with saved regs)
    movq    %rdi, 48(%rsp)    # ni
    movq    %rsi, 56(%rsp)    # nj
    movq    %rdx, 64(%rsp)    # nk
    movsd   %xmm0, 72(%rsp)   # alpha
    movsd   %xmm1, 80(%rsp)   # beta
    movq    %rcx, 88(%rsp)    # C
    movq    %r8,  96(%rsp)    # A
    movq    %r9,  104(%rsp)   # B

    # i = 0
    xorq    %rax, %rax

.Li_loop:
    movq    48(%rsp), %rcx    # ni
    cmpq    %rax, %rcx
    jge     .Ldone

    # r10 = &A[i * nk]
    movq    64(%rsp), %rcx    # nk
    imulq   %rax, %rcx
    movq    96(%rsp), %rdx    # A base
    leaq    (%rdx, %rcx, 8), %r10

    # r14 = &C[i * nj]
    movq    56(%rsp), %rcx    # nj
    imulq   %rax, %rcx
    movq    88(%rsp), %rdx    # C base
    leaq    (%rdx, %rcx, 8), %r14

    # j = 0
    xorq    %rbx, %rbx

.Lj_loop:
    movq    56(%rsp), %rcx    # nj
    cmpq    %rbx, %rcx
    jge     .Lnext_i

    movq    56(%rsp), %r9     # r9 = nj (B column stride)
    movq    64(%rsp), %r8     # r8 = nk (k loop bound)

    # r11 = &B[0][j]
    movq    104(%rsp), %rdx   # B base
    leaq    (%rdx, %rbx, 8), %r11

    # r12 = &C[i][j]
    leaq    (%r14, %rbx, 8), %r12

    # k-loop: accumulate dot product A[i,k] * B[k,j]
    movq    %r10, %r13        # r13 = &A[i][0]
    xorpd   %xmm0, %xmm0      # acc = 0
    xorq    %r15, %r15        # k = 0

.Lk_loop:
    movsd   (%r13), %xmm1     # A[i][k]
    movsd   (%r11), %xmm2     # B[k][j]
    mulsd   %xmm2, %xmm1      # product
    addsd   %xmm1, %xmm0      # acc += product
    addq    $8, %r13          # advance A pointer
    leaq    (%r11, %r9, 8), %r11  # advance B pointer by nj*8
    incq    %r15
    cmpq    %r8, %r15
    jne     .Lk_loop

    # C[i][j] = alpha * acc + beta * C[i][j]
    movsd   (%r12), %xmm1
    movsd   80(%rsp), %xmm2   # beta
    mulsd   %xmm2, %xmm1      # beta * C[i][j]
    movsd   72(%rsp), %xmm2   # alpha
    mulsd   %xmm2, %xmm0      # alpha * acc
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r12)

    incq    %rbx
    jmp     .Lj_loop

.Lnext_i:
    incq    %rax
    jmp     .Li_loop

.Ldone:
    # Restore callee-saved registers
    movq    8(%rsp), %rbx
    movq    16(%rsp), %r12
    movq    24(%rsp), %r13
    movq    32(%rsp), %r14
    movq    40(%rsp), %r15
    addq    $112, %rsp
    popq    %rbp
    ret

    .size gemm, . - gemm
