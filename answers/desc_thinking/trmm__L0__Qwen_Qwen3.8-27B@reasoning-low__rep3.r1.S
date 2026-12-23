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
    # %xmm0 = alpha

    subq $16, %rsp
    movsd %xmm0, (%rsp)  # save alpha for broadcast

    xorl %r11d, %r11d    # i = 0

.Li_loop:
    # rbx = &B[i*n]
    imulq %r13, %r11, %rax
    leaq (%r15, %rax, 8), %rbx

    # rcx = n * 8 (row length in bytes)
    movq %r13, %rcx
    shlq $3, %rcx

    # rdx = n % 4 (tail element count)
    movq %r13, %rdx
    andq $3, %rdx

    # k loop: k from i+1 to m-1
    leaq 1(%r11), %r10
    cmpq %r12, %r10
    jge .Lalpha_mult

.Lk_loop:
    # r8 = &A[k*m + i]
    imulq %r12, %r10, %rax
    addq %r11, %rax
    leaq (%r14, %rax, 8), %r8

    vbroadcastsd (%r8), %ymm2
    movsd (%r8), %xmm2

    # r9 = &B[k*n]
    imulq %r13, %r10, %rax
    leaq (%r15, %rax, 8), %r9

    # Vectorized j loop (4 doubles per iteration)
    xorl %eax, %eax
.Lj_vec:
    vmovupd (%rbx, %rax), %ymm0
    vmovupd (%r9, %rax), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx, %rax)
    addq $32, %rax
    cmpq %rcx, %rax
    jb .Lj_vec

    # Tail: process remaining 1-3 elements scalar
    testq %rdx, %rdx
    jz .Lk_next_k
    movq %rdx, %rsi
.Ltail:
    movsd (%r9, %rax), %xmm1
    mulsd %xmm2, %xmm1
    movsd (%rbx, %rax), %xmm3
    addsd %xmm1, %xmm3
    movsd %xmm3, (%rbx, %rax)
    addq $8, %rax
    decq %rsi
    jnz .Ltail

.Lk_next_k:
    incq %r10
    cmpq %r12, %r10
    jb .Lk_loop

.Lalpha_mult:
    # Scale row i by alpha
    vbroadcastsd (%rsp), %ymm0

    xorl %eax, %eax
    movq %r13, %rdx
    andq $3, %rdx

.Lalpha_vec:
    vmulpd (%rbx, %rax), %ymm0, %ymm1
    vmovupd %ymm1, (%rbx, %rax)
    addq $32, %rax
    cmpq %rcx, %rax
    jb .Lalpha_vec

    testq %rdx, %rdx
    jz .Li_next_i
    movq %rdx, %rsi
.Lalpha_tail:
    movsd (%rbx, %rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rbx, %rax)
    addq $8, %rax
    decq %rsi
    jnz .Lalpha_tail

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
