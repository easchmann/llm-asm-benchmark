.code64
.globl mm2
.text
.type mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    # Local: [rbp-8]=alpha, [rbp-16]=beta, [rbp-24]=stride_nj, [rbp-32]=stride_nl
    # Caller: [rbp+8]=B, [rbp+16]=C, [rbp+24]=D

    # Save parameters from registers and stack
    movq    %rdi, %r14              # r14 = ni
    movq    %rsi, %r15              # r15 = nj
    movq    %rdx, %r13              # r13 = nk
    movq    %rcx, %r12              # r12 = nl
    movq    %r9, %rbx               # rbx = A
    movq    8(%rbp), %r11           # r11 = B
    movq    16(%rbp), %r10          # r10 = C
    movq    24(%rbp), %rdi          # rdi = D
    # r8 already holds tmp
    movsd   %xmm0, -8(%rbp)         # save alpha
    movsd   %xmm1, -16(%rbp)        # save beta

    # Precompute strides
    movq    %r15, %rax
    salq    $3, %rax
    movq    %rax, -24(%rbp)         # stride_nj = nj*8
    movq    %r12, %rax
    salq    $3, %rax
    movq    %rax, -32(%rbp)         # stride_nl = nl*8

    # ============ STEP 1: tmp = A * B ============
    # tmp[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    xorq    %rcx, %rcx              # i = 0
.Li1:
    cmpq    %rcx, %r14
    jge     .Lend_i1

    xorq    %rdx, %rdx              # j = 0
.Lj1:
    cmpq    %rdx, %r15
    jge     .Lend_j1

    # rax = &A[i][0] = A + i*nk*8
    movq    %rcx, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    leaq    (%rax, %rbx), %rax

    # r9 = &B[0][j] = B + j*8
    movq    %rdx, %r9
    salq    $3, %r9
    leaq    (%r9, %r11), %r9

    # k loop: rsi = k counter
    xorpd   %xmm0, %xmm0
    xorq    %rsi, %rsi
.Lk1:
    cmpq    %rsi, %r13
    jge     .Lend_k1
    movsd   (%rax), %xmm1           # xmm1 = A[i][k]
    mulsd   (%r9), %xmm1            # xmm1 *= B[k][j]
    addsd   %xmm1, %xmm0            # xmm0 += product
    addq    $8, %rax                # next A element
    addq    -24(%rbp), %r9          # next B element (stride = nj*8)
    incq    %rsi
    jmp     .Lk1
.Lend_k1:

    # Store tmp[i][j] = xmm0
    # &tmp[i][j] = tmp + i*nj*8 + j*8
    movq    %rcx, %rax
    imulq   %r15, %rax
    salq    $3, %rax
    leaq    (%rax, %r8), %rax
    movq    %rdx, %r9
    salq    $3, %r9
    leaq    (%r9, %rax), %rax
    movsd   %xmm0, (%rax)

    incq    %rdx
    jmp     .Lj1
.Lend_j1:

    incq    %rcx
    jmp     .Li1
.Lend_i1:

    # ============ STEP 2: D[i][l] = alpha*(tmp*C)[i][l] + beta*D[i][l] ============
    xorq    %rcx, %rcx              # i = 0
.Li2:
    cmpq    %rcx, %r14
    jge     .Lend_i2

    xorq    %rdx, %rdx              # l = 0
.Lj2:
    cmpq    %rdx, %r12
    jge     .Lend_j2

    # rax = &tmp[i][0] = tmp + i*nj*8
    movq    %rcx, %rax
    imulq   %r15, %rax
    salq    $3, %rax
    leaq    (%rax, %r8), %rax

    # r9 = &C[0][l] = C + l*8
    movq    %rdx, %r9
    salq    $3, %r9
    leaq    (%r9, %r10), %r9

    # j loop: rsi = j counter
    xorpd   %xmm0, %xmm0
    xorq    %rsi, %rsi
.Lk2:
    cmpq    %rsi, %r15
    jge     .Lend_k2
    movsd   (%rax), %xmm1           # xmm1 = tmp[i][j]
    mulsd   (%r9), %xmm1            # xmm1 *= C[j][l]
    addsd   %xmm1, %xmm0            # xmm0 += product
    addq    $8, %rax                # next tmp element
    addq    -32(%rbp), %r9          # next C element (stride = nl*8)
    incq    %rsi
    jmp     .Lk2
.Lend_k2:

    # D[i][l] = alpha * xmm0 + beta * D[i][l]
    # &D[i][l] = D + i*nl*8 + l*8
    movq    %rcx, %rax
    imulq   %r12, %rax
    salq    $3, %rax
    leaq    (%rax, %rdi), %rax
    movq    %rdx, %r9
    salq    $3, %r9
    leaq    (%r9, %rax), %rax      # rax = &D[i][l]

    movsd   (%rax), %xmm1           # xmm1 = D[i][l] (old value)
    movsd   -8(%rbp), %xmm2         # xmm2 = alpha
    mulsd   %xmm2, %xmm0           # xmm0 = alpha * sum
    movsd   -16(%rbp), %xmm2        # xmm2 = beta
    mulsd   %xmm2, %xmm1           # xmm1 = beta * D_old
    addsd   %xmm1, %xmm0           # xmm0 = alpha*sum + beta*D_old
    movsd   %xmm0, (%rax)          # store D[i][l]

    incq    %rdx
    jmp     .Lj2
.Lend_j2:

    incq    %rcx
    jmp     .Li2
.Lend_i2:

    # Epilogue
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
