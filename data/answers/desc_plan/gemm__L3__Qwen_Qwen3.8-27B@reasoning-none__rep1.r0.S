    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    movq  8(%rsp), %rbx       # A
    movq 16(%rsp), %r12       # B
    movq  %rdi, %r13          # ni
    movq  %rsi, %r14          # nj
    movq  %rdx, %r15          # nk

    # alpha in rcx, beta in r8, C in r9
    movq  %rcx, 48(%rsp)
    movq  %r8,  56(%rsp)
    vbroadcastsd 48(%rsp), %ymm0
    vbroadcastsd 56(%rsp), %ymm1

    xorq  %r10, %r10          # i = 0

.Li_loop:
    cmpq  %r13, %r10
    jge   .Ldone

    # ptrA = A + i * nk * 8
    movq  %r10, %rcx
    imulq %r15, %rcx
    shlq  $3, %rcx
    leaq  (%rbx, %rcx), %r11

    # ptrC = C + i * nj * 8
    movq  %r10, %rcx
    imulq %r14, %rcx
    shlq  $3, %rcx
    leaq  (%r9, %rcx), %r8

    xorq  %rcx, %rcx          # j = 0

.Lj_loop:
    cmpq  %r14, %rcx
    jge   .Lnext_i

    # Check for full block
    leaq  (%rcx, $4), %rdx
    cmpq  %r14, %rdx
    jg    .Lj_tail

    # Save j
    movq  %rcx, 64(%rsp)

    # ymm2 = beta * C[i, j:j+3]
    movq  %rcx, %rdx
    shlq  $3, %rdx
    leaq  (%r8, %rdx), %rdx
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2

    xorq  %rax, %rax
    movq  %r15, %rdx

.Lk_loop:
    # A[i,k]
    movq  %rax, %rcx
    shlq  $3, %rcx
    leaq  (%r11, %rcx), %rcx
    vbroadcastsd (%rcx), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3

    # B[k, j:j+3]
    movq  %rax, %rdx
    imulq %r14, %rdx
    shlq  $3, %rdx
    leaq  (%r12, %rdx), %rdx
    movq  64(%rsp), %rcx
    shlq  $3, %rcx
    addq  %rcx, %rdx
    vmovupd (%rdx), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    incq  %rax
    cmpq  %r15, %rax
    jl    .Lk_loop

    movq  64(%rsp), %rcx
    shlq  $3, %rcx
    leaq  (%r8, %rcx), %rcx
    vmovupd %ymm2, (%rcx)

    addq  $4, %rcx
    jmp   .Lj_loop

.Lj_tail:
.Ltail_elem:
    cmpq  %r14, %rcx
    jge   .Lnext_i

    # Save C address
    movq  %rcx, %rdx
    shlq  $3, %rdx
    leaq  (%r8, %rdx), %r9      # r9 = &C[i, j]

    movsd (%r9), %xmm2
    vmulsd 56(%rsp), %xmm2, %xmm2

    movq  %rcx, %r10
    shlq  $3, %r10              # r10 = j * 8

    xorq  %rax, %rax
    movq  %r15, %rdx

.Lk_tail:
    movq  %rax, %rcx
    shlq  $3, %rcx
    leaq  (%r11, %rcx), %rcx
    movsd (%rcx), %xmm3
    vmulsd 48(%rsp), %xmm3, %xmm3

    movq  %rax, %rdx
    imulq %r14, %rdx
    shlq  $3, %rdx
    leaq  (%r12, %rdx), %rdx
    addq  %r10, %rdx
    movsd (%rdx), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2

    incq  %rax
    cmpq  %r15, %rax
    jl    .Lk_tail

    movsd %xmm2, (%r9)

    incq  %rcx
    jmp   .Ltail_elem

.Lnext_i:
    incq  %r10
    jmp   .Li_loop

.Ldone:
    popq  %rbp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    ret
