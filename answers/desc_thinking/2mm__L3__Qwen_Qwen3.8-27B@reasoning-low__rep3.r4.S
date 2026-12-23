.code64
.globl mm2
.text
.type mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $88, %rsp

    # Save callee-saved registers
    movq    %rbx, 80(%rsp)
    movq    %r12, 72(%rsp)
    movq    %r13, 64(%rsp)
    movq    %r14, 56(%rsp)
    movq    %r15, 48(%rsp)

    # Parameters (System V AMD64 ABI):
    # Int/ptr: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    # Stack:   [rbp+16]=B, [rbp+24]=C, [rbp+32]=D
    # FP:      xmm0=alpha, xmm1=beta

    movq    %rdi, %r14          # r14 = ni
    movq    %rsi, %r15          # r15 = nj
    movq    %rdx, %r13          # r13 = nk
    movq    %rcx, %r12          # r12 = nl
    movq    %r8, %r11           # r11 = tmp
    # r9 = A
    movq    16(%rbp), %r8       # r8 = B
    movq    24(%rbp), %r10      # r10 = C
    movq    32(%rbp), %rdi      # rdi = D

    movsd   %xmm0, 0(%rsp)      # alpha
    movsd   %xmm1, 8(%rsp)      # beta

    # Precompute strides
    movq    %r15, %rax
    salq    $3, %rax
    movq    %rax, 16(%rsp)      # 16(%rsp) = nj8 = nj*8

    movq    %r12, %rax
    salq    $3, %rax
    movq    %rax, 24(%rsp)      # 24(%rsp) = nl8 = nl*8

    # ================================================================
    # STEP 1: tmp[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # A is ni x nk, B is nk x nj (both row-major)
    # ================================================================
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
    leaq    (%rax, %r9), %rax

    # rbx = &B[0][j] = B + j*8
    movq    %rdx, %rbx
    salq    $3, %rbx
    leaq    (%rbx, %r8), %rbx

    # k loop
    xorpd   %xmm0, %xmm0
    xorq    %rsi, %rsi              # k = 0
.Lk1:
    cmpq    %rsi, %r13
    jge     .Lend_k1
    movsd   (%rax), %xmm1           # A[i][k]
    mulsd   (%rbx), %xmm1           # A[i][k] * B[k][j]
    addsd   %xmm1, %xmm0            # accumulate
    addq    $8, %rax                # A pointer += 8
    addq    16(%rsp), %rbx          # B pointer += nj8
    incq    %rsi
    jmp     .Lk1
.Lend_k1:

    # Store: tmp[i][j] = xmm0
    # &tmp[i][j] = tmp + (i*nj + j)*8
    movq    %rcx, %rax
    imulq   %r15, %rax
    addq    %rdx, %rax
    salq    $3, %rax
    leaq    (%rax, %r11), %rax
    movsd   %xmm0, (%rax)

    incq    %rdx
    jmp     .Lj1
.Lend_j1:

    incq    %rcx
    jmp     .Li1
.Lend_i1:

    # ================================================================
    # STEP 2: D[i][l] = alpha*(tmp*C)[i][l] + beta*D[i][l]
    # (tmp*C)[i][l] = sum_{j=0}^{nj-1} tmp[i][j] * C[j][l]
    # tmp is ni x nj, C is nj x nl (both row-major)
    # ================================================================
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
    leaq    (%rax, %r11), %rax

    # rbx = &C[0][l] = C + l*8
    movq    %rdx, %rbx
    salq    $3, %rbx
    leaq    (%rbx, %r10), %rbx

    # j loop
    xorpd   %xmm0, %xmm0
    xorq    %rsi, %rsi              # j = 0
.Lk2:
    cmpq    %rsi, %r15
    jge     .Lend_k2
    movsd   (%rax), %xmm1           # tmp[i][j]
    mulsd   (%rbx), %xmm1           # tmp[i][j] * C[j][l]
    addsd   %xmm1, %xmm0            # accumulate
    addq    $8, %rax                # tmp pointer += 8
    addq    24(%rsp), %rbx          # C pointer += nl8
    incq    %rsi
    jmp     .Lk2
.Lend_k2:

    # D[i][l] = alpha * xmm0 + beta * D[i][l]
    # &D[i][l] = D + (i*nl + l)*8
    movq    %rcx, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    salq    $3, %rax
    leaq    (%rax, %rdi), %rax

    movsd   (%rax), %xmm1           # old D[i][l]
    movsd   0(%rsp), %xmm2          # alpha
    mulsd   %xmm2, %xmm0            # alpha * sum
    movsd   8(%rsp), %xmm2          # beta
    mulsd   %xmm2, %xmm1            # beta * old_D
    addsd   %xmm1, %xmm0            # result
    movsd   %xmm0, (%rax)           # store D[i][l]

    incq    %rdx
    jmp     .Lj2
.Lend_j2:

    incq    %rcx
    jmp     .Li2
.Lend_i2:

    # Epilogue: restore callee-saved registers
    movq    80(%rsp), %rbx
    movq    72(%rsp), %r12
    movq    64(%rsp), %r13
    movq    56(%rsp), %r14
    movq    48(%rsp), %r15

    movq    %rbp, %rsp
    popq    %rbp
    ret

.size mm2, .-mm2
