    .text
    .code64
    .globl mm2
    .type mm2, @function

mm2:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    pushq %r10

    # Load stack arguments into registers
    # After 7 pushes (56 bytes) + return address (8 bytes):
    # B at [rsp+64], C at [rsp+72], D at [rsp+80]
    movq 64(%rsp), %rbx      # rbx = B
    movq 72(%rsp), %r12      # r12 = C
    movq 80(%rsp), %r13      # r13 = D
    # %rdi=ni, %rsi=nj, %rdx=nk, %rcx=nl
    # %xmm0=alpha, %xmm1=beta
    # %r8=tmp, %r9=A, %rbx=B, %r12=C, %r13=D

    # ========== Step 1: tmp = A * B ==========
    # tmp[i*nj + j] = sum_k A[i*nk+k] * B[k*nj+j]
    xorq %r14, %r14          # i = 0
.Li1:
    cmpq %rdi, %r14
    jge .Lend_i1
    xorq %r15, %r15          # j = 0
.Lj1:
    cmpq %rsi, %r15
    jge .Lend_j1
    xorq %r11, %r11          # k = 0
    xorpd %xmm2, %xmm2       # acc = 0
.Lk1:
    cmpq %rdx, %r11
    jge .Lend_k1
    # A[i*nk + k]
    movq %r14, %rax
    imulq %rdx, %rax         # rax = i*nk
    addq %r11, %rax          # rax = i*nk + k
    shlq $3, %rax            # rax = (i*nk+k)*8 bytes
    movsd (%r9, %rax), %xmm3
    # B[k*nj + j]
    movq %r11, %r10
    imulq %rsi, %r10         # r10 = k*nj
    addq %r15, %r10          # r10 = k*nj + j
    shlq $3, %r10            # r10 = (k*nj+j)*8 bytes
    mulsd (%rbx, %r10), %xmm3
    addsd %xmm3, %xmm2
    incq %r11
    jmp .Lk1
.Lend_k1:
    # tmp[i*nj + j] = acc
    movq %r14, %rax
    imulq %rsi, %rax         # rax = i*nj
    addq %r15, %rax          # rax = i*nj + j
    shlq $3, %rax
    movsd %xmm2, (%r8, %rax)
    incq %r15
    jmp .Lj1
.Lend_j1:
    incq %r14
    jmp .Li1
.Lend_i1:

    # ========== Step 2: D = alpha*(tmp*C) + beta*D ==========
    # D[i*nl + j] = alpha * sum_k tmp[i*nj+k] * C[k*nl+j] + beta * D[i*nl+j]
    xorq %r14, %r14          # i = 0
.Li2:
    cmpq %rdi, %r14
    jge .Lend_i2
    xorq %r15, %r15          # j = 0
.Lj2:
    cmpq %rcx, %r15
    jge .Lend_j2
    xorq %r11, %r11          # k = 0
    xorpd %xmm2, %xmm2       # acc = 0
.Lk2:
    cmpq %rsi, %r11
    jge .Lend_k2
    # tmp[i*nj + k]
    movq %r14, %rax
    imulq %rsi, %rax         # rax = i*nj
    addq %r11, %rax          # rax = i*nj + k
    shlq $3, %rax
    movsd (%r8, %rax), %xmm3
    # C[k*nl + j]
    movq %r11, %r10
    imulq %rcx, %r10         # r10 = k*nl
    addq %r15, %r10          # r10 = k*nl + j
    shlq $3, %r10
    mulsd (%r12, %r10), %xmm3
    addsd %xmm3, %xmm2
    incq %r11
    jmp .Lk2
.Lend_k2:
    # D[i*nl + j] = alpha * acc + beta * D[i*nl + j]
    movq %r14, %rax
    imulq %rcx, %rax         # rax = i*nl
    addq %r15, %rax          # rax = i*nl + j
    shlq $3, %rax
    movsd %xmm0, %xmm5       # xmm5 = alpha
    mulsd %xmm2, %xmm5       # xmm5 = alpha * acc
    movsd (%r13, %rax), %xmm6  # xmm6 = D[i*nl+j]
    mulsd %xmm1, %xmm6       # xmm6 = beta * D[i*nl+j]
    addsd %xmm6, %xmm5       # xmm5 = alpha*acc + beta*D
    movsd %xmm5, (%r13, %rax)
    incq %r15
    jmp .Lj2
.Lend_j2:
    incq %r14
    jmp .Li2
.Lend_i2:

    popq %r10
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size mm2, .-mm2
