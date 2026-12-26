.text
.globl trmm

trmm:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12      # m
    movq %rsi, %r13      # n
    movq %rdx, %r14      # A
    movq %rcx, %r15      # B

    # Save alpha to stack
    subq $16, %rsp
    movsd %xmm0, (%rsp)

    # i = 0
    xorl %r11d, %r11d

.Li_loop:
    # rbx = &B[i*n]
    imulq %r13, %r11, %rax
    leaq (%r15, %rax, 8), %rbx

    # rcx = n * 8 (row length in bytes)
    movq %r13, %rcx
    shlq $3, %rcx

    # rdx = n % 2 (tail element count for SSE2)
    movq %r13, %rdx
    andq $1, %rdx

    # k loop: k from i+1 to m-1
    leaq 1(%r11), %r10
    cmpq %r12, %r10
    jge .Lalpha_mult

.Lk_loop:
    # r8 = &A[k*m + i]
    imulq %r12, %r10, %rax
    addq %r11, %rax
    leaq (%r14, %rax, 8), %r8

    # Load A[k*m + i] and broadcast to both lanes
    movsd (%r8), %xmm2
    movlhps %xmm2, %xmm2    # xmm2 = [a, a]

    # r9 = &B[k*n]
    imulq %r13, %r10, %rax
    leaq (%r15, %rax, 8), %r9

    # Vectorized j loop (2 doubles per iteration)
    xorl %eax, %eax
.Lj_vec:
    movupd (%rbx, %rax), %xmm0
    movupd (%r9, %rax), %xmm1
    mulpd  %xmm2, %xmm1
    addpd  %xmm1, %xmm0
    movupd %xmm0, (%rbx, %rax)
    addq $16, %rax
    cmpq %rcx, %rax
    jb .Lj_vec

    # Tail: process remaining 1 element scalar
    testq %rdx, %rdx
    jz .Lk_next_k
    movsd (%r9, %rax), %xmm1
    mulsd %xmm2, %xmm1
    movsd (%rbx, %rax), %xmm3
    addsd %xmm1, %xmm3
    movsd %xmm3, (%rbx, %rax)

.Lk_next_k:
    incq %r10
    cmpq %r12, %r10
    jb .Lk_loop

.Lalpha_mult:
    # Scale row i by alpha
    movsd (%rsp), %xmm0
    movlhps %xmm0, %xmm0    # xmm0 = [alpha, alpha]

    xorl %eax, %eax
    movq %r13, %rdx
    andq $1, %rdx

.Lalpha_vec:
    movupd (%rbx, %rax), %xmm1
    mulpd  %xmm0, %xmm1
    movupd %xmm1, (%rbx, %rax)
    addq $16, %rax
    cmpq %rcx, %rax
    jb .Lalpha_vec

    testq %rdx, %rdx
    jz .Li_next_i
    movsd (%rbx, %rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rbx, %rax)

.Li_next_i:
    incq %r11
    cmpq %r12, %r11
    jb .Li_loop

    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
