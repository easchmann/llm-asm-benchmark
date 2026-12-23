.code64
.globl mm2
.text
.type mm2, @function

mm2:
    pushq rbp
    movq rbp, rsp
    pushq rbx
    pushq r12
    pushq r13
    pushq r14
    pushq r15
    subq $96, rsp

    # Save all parameters to local variables
    # [rbp-48]  = ni
    # [rbp-56]  = nj
    # [rbp-64]  = nk
    # [rbp-72]  = nl
    # [rbp-80]  = alpha
    # [rbp-88]  = beta
    # [rbp-96]  = tmp
    # [rbp-104] = A
    # [rbp-112] = B
    # [rbp-120] = C
    # [rbp-128] = D
    movq  rdi, [rbp-48]
    movq  rsi, [rbp-56]
    movq  rdx, [rbp-64]
    movq  rcx, [rbp-72]
    movsd xmm0, [rbp-80]
    movsd xmm1, [rbp-88]
    movq  r8, [rbp-96]
    movq  r9, [rbp-104]
    movq  [rbp+16], [rbp-112]
    movq  [rbp+24], [rbp-120]
    movq  [rbp+32], [rbp-128]

    # =============================================================
    # STEP 1: tmp = A * B
    # A: ni x nk, B: nk x nj, tmp: ni x nj
    # tmp[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # =============================================================
    movq r14, [rbp-48]        # r14 = ni
    movq r15, [rbp-56]        # r15 = nj
    movq r13, [rbp-64]        # r13 = nk
    movq rax, [rbp-104]       # rax = A
    movq rbx, [rbp-112]       # rbx = B
    movq rcx, [rbp-96]        # rcx = tmp
    movq r12, r13
    salq $3, r12              # r12 = nk * 8
    movq rdi, r15
    salq $3, rdi              # rdi = nj * 8

    xorq r8, r8               # i = 0
.Li1:
    cmpq r8, r14
    jge .Li1_end
    # r9 = &A[i][0] = A + i * nk * 8
    movq r9, r8
    imulq r12, r9
    leaq (r9, rax), r9

    xorq r10, r10             # j = 0
.Lj1:
    cmpq r10, r15
    jge .Lj1_end
    # rsi = &B[0][j] = B + j * 8
    leaq (r10*8, rbx), rsi

    # Inner k loop: accumulate dot product
    xorpd xmm0, xmm0          # sum = 0.0
    movq rdx, r9              # rdx = A element pointer
    xorq r11, r11             # r11 = k = 0
    .Lk1:
    cmpq r11, r13
    jge .Lk1_end
    movsd xmm1, (rdx)         # xmm1 = A[i][k]
    mulsd xmm1, (rsi)         # xmm1 = A[i][k] * B[k][j]
    addsd xmm0, xmm1          # sum += A[i][k] * B[k][j]
    addq $8, rdx              # next A element
    addq rdi, rsi             # next B element (stride = nj*8)
    incq r11
    jmp .Lk1
    .Lk1_end:

    # Store tmp[i][j] = sum
    # addr = tmp + i * nj * 8 + j * 8
    movq r9, r8
    imulq rdi, r9
    leaq (r9, rcx), r9
    movsd xmm0, (r9, r10*8)

    incq r10
    jmp .Lj1
    .Lj1_end:

    incq r8
    jmp .Li1
    .Li1_end:

    # =============================================================
    # STEP 2: D = alpha * (tmp * C) + beta * D
    # D: ni x nl, tmp: ni x nj, C: nj x nl
    # D[i][l] = alpha * (sum_{j=0}^{nj-1} tmp[i][j] * C[j][l]) + beta * D[i][l]
    # =============================================================
    movq r14, [rbp-48]        # r14 = ni
    movq r15, [rbp-56]        # r15 = nj
    movq r13, [rbp-72]        # r13 = nl
    movq rcx, [rbp-96]        # rcx = tmp
    movq rbx, [rbp-120]       # rbx = C
    movq rax, [rbp-128]       # rax = D
    movsd xmm2, [rbp-80]      # xmm2 = alpha
    movsd xmm3, [rbp-88]      # xmm3 = beta
    movq r12, r15
    salq $3, r12              # r12 = nj * 8
    movq rdi, r13
    salq $3, rdi              # rdi = nl * 8

    xorq r8, r8               # i = 0
.Li2:
    cmpq r8, r14
    jge .Li2_end
    # r11 = &D[i][0] = D + i * nl * 8
    movq r11, r8
    imulq rdi, r11
    leaq (r11, rax), r11

    xorq r10, r10             # l = 0
.Lj2:
    cmpq r10, r13
    jge .Lj2_end

    # r9 = &tmp[i][0] = tmp + i * nj * 8
    movq r9, r8
    imulq r12, r9
    leaq (r9, rcx), r9
    # rdx = &C[0][l] = C + l * 8
    leaq (r10*8, rbx), rdx

    # Inner j loop: accumulate dot product
    xorpd xmm0, xmm0          # sum = 0.0
    xorq rsi, rsi             # j = 0
    .Lk2:
    cmpq rsi, r15
    jge .Lk2_end
    movsd xmm1, (r9)          # xmm1 = tmp[i][j]
    mulsd xmm1, (rdx)         # xmm1 = tmp[i][j] * C[j][l]
    addsd xmm0, xmm1          # sum += tmp[i][j] * C[j][l]
    addq $8, r9               # next tmp element
    addq rdi, rdx             # next C element (stride = nl*8)
    incq rsi
    jmp .Lk2
    .Lk2_end:

    # D[i][l] = alpha * sum + beta * D[i][l]
    movsd xmm1, (r11)         # xmm1 = D[i][l] (current)
    mulsd xmm0, xmm2          # xmm0 = alpha * sum
    mulsd xmm1, xmm3          # xmm1 = beta * D[i][l]
    addsd xmm0, xmm1          # xmm0 = alpha * sum + beta * D[i][l]
    movsd xmm0, (r11)         # store D[i][l]

    addq $8, r11              # next D element in row
    incq r10
    jmp .Lj2
    .Lj2_end:

    incq r8
    jmp .Li2
    .Li2_end:

    # Epilogue: restore callee-saved registers and return
    addq $96, rsp
    popq r15
    popq r14
    popq r13
    popq r12
    popq rbx
    popq rbp
    ret

.size mm2, .-mm2
