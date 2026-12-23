.globl mm2
.type mm2, @function

.text

mm2:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $24, %rsp

    # Save pointer arguments into callee-saved registers
    movq %r8, %r12            # r12 = tmp
    movq %r9, %r13            # r13 = A
    movq 80(%rsp), %r14       # r14 = B
    movq 88(%rsp), %r15       # r15 = C
    movq 96(%rsp), %rbx       # rbx = D
    movq %rcx, (%rsp)         # save nl on stack (rcx will be clobbered)

    # ===== PART 1: tmp = alpha * A * B =====
    # rdi=ni, rsi=nj, rdx=nk, xmm0=alpha
    # r12=tmp, r13=A, r14=B

    # Precompute B_stride = nj * 8
    movq %rsi, %rcx
    salq $3, %rcx             # rcx = B_stride

    xorl %eax, %eax           # i = 0
.Lp1_i:
    xorl %r8d, %r8d           # j = 0
.Lp1_j:
    # A_ptr = A + i * nk * 8
    movq %rax, %r10
    imulq %rdx, %r10
    salq $3, %r10
    addq %r13, %r10

    # B_ptr = B + j * 8
    movq %r8, %r9
    salq $3, %r9
    addq %r14, %r9

    # k loop: accumulate A[i][k] * B[k][j]
    movq %rdx, %r11           # k = nk
    xorpd %xmm2, %xmm2
.Lp1_k:
    movsd (%r10), %xmm3
    movsd (%r9), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    addq $8, %r10
    addq %rcx, %r9
    decq %r11
    jnz .Lp1_k

    # tmp[i*nj + j] = alpha * sum
    mulsd %xmm0, %xmm2
    movq %rax, %r10
    imulq %rsi, %r10          # r10 = i * nj
    addq %r8, %r10            # r10 = i * nj + j
    salq $3, %r10             # r10 = (i * nj + j) * 8
    addq %r12, %r10           # r10 = tmp + (i * nj + j) * 8
    movsd %xmm2, (%r10)

    incq %r8
    cmpq %rsi, %r8
    jne .Lp1_j

    incq %rax
    cmpq %rdi, %rax
    jne .Lp1_i

    # ===== PART 2: D = beta * D + tmp * C =====
    # Reload nl
    movq (%rsp), %rcx         # rcx = nl

    # C_stride = nl * 8
    movq %rcx, %r13
    salq $3, %r13             # r13 = C_stride

    xorl %eax, %eax           # i = 0
.Lp2_i:
    xorl %r8d, %r8d           # j = 0
.Lp2_j:
    # D_ptr = D + (i*nl + j) * 8
    movq %rax, %r10
    imulq %rcx, %r10          # r10 = i * nl
    addq %r8, %r10            # r10 = i * nl + j
    salq $3, %r10             # r10 = (i * nl + j) * 8
    addq %rbx, %r10           # r10 = D + (i * nl + j) * 8

    # val = beta * D[i][j]
    movsd (%r10), %xmm2
    mulsd %xmm1, %xmm2

    # tmp_ptr = tmp + i * nj * 8
    movq %rax, %r9
    imulq %rsi, %r9
    salq $3, %r9
    addq %r12, %r9

    # C_ptr = C + j * 8
    movq %r8, %r11
    salq $3, %r11
    addq %r15, %r11

    # k loop: accumulate tmp[i][k] * C[k][j]
    movq %rsi, %r14           # k = nj
.Lp2_k:
    movsd (%r9), %xmm3
    movsd (%r11), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    addq $8, %r9
    addq %r13, %r11
    decq %r14
    jnz .Lp2_k

    # D[i][j] = val
    movsd %xmm2, (%r10)

    incq %r8
    cmpq %rcx, %r8
    jne .Lp2_j

    incq %rax
    cmpq %rdi, %rax
    jne .Lp2_i

    # Epilogue
    addq $24, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
