    .text
    .globl gemm
    .type gemm, @function

gemm:
    # System V: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta,
    #           rcx=C, r8=A, r9=B

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp               # alignment

    # Registers:
    # rdi = i counter
    # rsi = j counter
    # rdx = k counter
    # rcx = C pointer
    # r8  = A pointer
    # r9  = B pointer
    # r10 = nj
    # r11 = nk
    # r12 = ni
    # r13 = row offset for C
    # r14 = row offset for A
    # r15 = B row stride (nj)
    # xmm3 = alpha
    # xmm4 = beta

    movq    %rdi, %r12             # ni
    movq    %rsi, %r10             # nj
    movq    %rdx, %r11             # nk

    vmovsd  %xmm0, %xmm0, %xmm3
    vmovsd  %xmm1, %xmm1, %xmm4

    # Precompute strides
    # C row stride = nj * 8
    # A row stride = nk * 8
    # B row stride = nj * 8
    imulq   $8, %r10, %r13         # C row stride (bytes)
    imulq   $8, %r11, %r14         # A row stride (bytes)
    movq    %r10, %r15
    imulq   $8, %r15, %r15         # B row stride (bytes)

    xorq    %rdi, %rdi             # i = 0

.Li_loop:
    cmpq    %r12, %rdi
    jge     .Ldone

    # C row pointer
    movq    %rcx, %rax             # base C
    imulq   %rdi, %r13, %rdx       # offset
    addq    %rdx, %rax

    # First loop: scale C[i][j] by beta
    xorq    %rsi, %rsi             # j = 0
.Lbeta_j_loop:
    cmpq    %r10, %rsi
    jge     .Lbeta_done

    vmovsd  (%rax, %rsi, 8), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax, %rsi, 8)

    incq    %rsi
    jmp     .Lbeta_j_loop

.Lbeta_done:

    # Second loop: for k, for j: C[i][j] += alpha * A[i][k] * B[k][j]
    xorq    %rdx, %rdx             # k = 0
.Lk_loop:
    cmpq    %r11, %rdx
    jge     .Lk_done

    # A[i][k]
    movq    %r8, %rsi
    imulq   %rdi, %r14, %rcx       # offset for A row i
    addq    %rcx, %rsi
    vmovsd  (%rsi, %rdx, 8), %xmm0 # a_ik
    vmulsd  %xmm3, %xmm0, %xmm0    # alpha * a_ik

    # Compute B row stride (nj * 8) already in r15
    # B[k][j] pointer
    movq    %r9, %rsi
    imulq   %rdx, %r15, %rcx       # B row offset
    addq    %rcx, %rsi

    # j loop
    xorq    %rcx, %rcx             # j = 0
.Lj_loop:
    cmpq    %r10, %rcx
    jge     .Lj_done

    vmovsd  (%rsi, %rcx, 8), %xmm1 # B[k][j]
    vmulsd  %xmm0, %xmm1, %xmm1    # alpha*a_ik*b
    vmovsd  (%rax, %rcx, 8), %xmm2 # C[i][j]
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax, %rcx, 8)

    incq    %rcx
    jmp     .Lj_loop
.Lj_done:

    incq    %rdx
    jmp     .Lk_loop
.Lk_done:

    # Next i
    incq    %rdi
    jmp     .Li_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemm, .-gemm
