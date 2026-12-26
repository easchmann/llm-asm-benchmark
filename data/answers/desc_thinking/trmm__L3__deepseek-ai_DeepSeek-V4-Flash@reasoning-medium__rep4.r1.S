.globl trmm
.text
trmm:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movapd %xmm0, %xmm15          # alpha in xmm15

    movq %rdi, %r12               # m
    movq %rsi, %r13               # n
    movq %rcx, %r14               # A
    movq %r8,  %r15               # B

    xorq %rbx, %rbx               # i = 0

.L_i_loop:
    cmpq %r12, %rbx
    jge .L_done

    # r8 = &B[i][0]
    movq %rbx, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %r15, %rax
    movq %rax, %r8

    xorq %rsi, %rsi               # j = 0

.L_j_loop:
    cmpq %r13, %rsi
    jge .L_next_i

    movsd (%r8,%rsi,8), %xmm0     # sum = B[i][j]

    leaq 1(%rbx), %rcx            # k = i + 1
    cmpq %r12, %rcx
    jge .L_scale_store

.L_k_loop:
    # a = A[k*m + i]
    movq %rcx, %rax
    imulq %r12, %rax
    addq %rbx, %rax
    shlq $3, %rax
    movsd (%r14,%rax), %xmm1

    # b = B[k][j]
    movq %rcx, %rax
    imulq %r13, %rax
    shlq $3, %rax
    addq %r15, %rax
    movsd (%rax,%rsi,8), %xmm2

    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    incq %rcx
    cmpq %r12, %rcx
    jl .L_k_loop

.L_scale_store:
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%r8,%rsi,8)

    incq %rsi
    jmp .L_j_loop

.L_next_i:
    incq %rbx
    jmp .L_i_loop

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
