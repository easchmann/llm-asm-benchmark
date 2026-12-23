.globl mm2
.type mm2, @function
.text

mm2:
    pushq %rbp
    pushq %r15
    pushq %r14
    pushq %r13
    pushq %r12
    pushq %rbx
    pushq %r11
    pushq %r10
    subq $16, %rsp

    # Save floating point args: alpha in xmm0, beta in xmm1
    movsd %xmm0, %xmm2   # xmm2 = alpha
    movsd %xmm1, %xmm3   # xmm3 = beta

    # Save integer args
    movq %rdi, %r12      # r12 = ni
    movq %rsi, %r13      # r13 = nj
    movq %rdx, %r14      # r14 = nk
    movq %rcx, %r15      # r15 = nl

    # Save pointer args
    # tmp is in r8, A is in r9
    # B, C, D are on the stack at offsets 88, 96, 104 from rsp
    movq %r8, %rbx       # rbx = tmp
    movq %r9, %r11       # r11 = A
    movq 88(%rsp), %r10  # r10 = B
    movq 96(%rsp), %r9   # r9 = C
    movq 104(%rsp), %r8  # r8 = D

    # Now:
    # r12 = ni, r13 = nj, r14 = nk, r15 = nl
    # rbx = tmp, r11 = A, r10 = B, r9 = C, r8 = D
    # xmm2 = alpha, xmm3 = beta

    # Step 1: tmp[i*nj+j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
    xorl %eax, %eax
.L1_i:
    cmpq %r12, %rax
    jge .L1_done
    xorl %esi, %esi
.L1_j:
    cmpq %r13, %rsi
    jge .L1_next_i
    xorpd %xmm0, %xmm0
    xorl %edx, %edx
.L1_k:
    # A[i*nk + k] at r11 + (rax*r14 + rdx)*8
    movq %r14, %rcx
    imulq %rax, %rcx
    addq %rdx, %rcx
    salq $3, %rcx
    leaq (%r11, %rcx), %rcx
    movsd (%rcx), %xmm1
    # B[k*nj + j] at r10 + (rdx*r13 + rsi)*8
    movq %r13, %rcx
    imulq %rdx, %rcx
    addq %rsi, %rcx
    salq $3, %rcx
    leaq (%r10, %rcx), %rcx
    mulsd (%rcx), %xmm1
    addsd %xmm1, %xmm0
    incq %rdx
    cmpq %r14, %rdx
    jl .L1_k
    # tmp[i*nj + j] = alpha * sum
    movq %r13, %rcx
    imulq %rax, %rcx
    addq %rsi, %rcx
    salq $3, %rcx
    leaq (%rbx, %rcx), %rcx
    mulsd %xmm2, %xmm0
    movsd %xmm0, (%rcx)
    incq %rsi
    jmp .L1_j
.L1_next_i:
    incq %rax
    jmp .L1_i
.L1_done:

    # Step 2: D[i*nl+j] = sum_{k=0}^{nj-1} tmp[i*nj+k] * C[k*nl+j] + beta * D[i*nl+j]
    xorl %eax, %eax
.L2_i:
    cmpq %r12, %rax
    jge .L2_done
    xorl %esi, %esi
.L2_j:
    cmpq %r15, %rsi
    jge .L2_next_i
    xorpd %xmm0, %xmm0
    xorl %edx, %edx
.L2_k:
    # tmp[i*nj + k] at rbx + (rax*r13 + rdx)*8
    movq %r13, %rcx
    imulq %rax, %rcx
    addq %rdx, %rcx
    salq $3, %rcx
    leaq (%rbx, %rcx), %rcx
    movsd (%rcx), %xmm1
    # C[k*nl + j] at r9 + (rdx*r15 + rsi)*8
    movq %r15, %rcx
    imulq %rdx, %rcx
    addq %rsi, %rcx
    salq $3, %rcx
    leaq (%r9, %rcx), %rcx
    mulsd (%rcx), %xmm1
    addsd %xmm1, %xmm0
    incq %rdx
    cmpq %r13, %rdx
    jl .L2_k
    # D[i*nl+j] = sum + beta * D[i*nl+j]
    movq %r15, %rcx
    imulq %rax, %rcx
    addq %rsi, %rcx
    salq $3, %rcx
    leaq (%r8, %rcx), %rcx
    movsd (%rcx), %xmm1
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rcx)
    incq %rsi
    jmp .L2_j
.L2_next_i:
    incq %rax
    jmp .L2_i
.L2_done:

    addq $16, %rsp
    popq %r10
    popq %r11
    popq %rbx
    popq %r12
    popq %r13
    popq %r14
    popq %r15
    popq %rbp
    ret

.size mm2, .-mm2
