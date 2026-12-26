    .globl gemm
    .text
    .type gemm, @function

gemm:
    pushq  %rbp
    pushq  %rbx
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15
    subq   $24, %rsp

    # Save arguments
    movq   %rdi, %r14          # r14 = ni
    movq   %rsi, %r15          # r15 = nj
    movq   %rdx, %rbx          # rbx = nk
    movq   %rcx, %r12          # r12 = C base
    movq   %r8,  %r13          # r13 = A base
    movq   %r9,  %rbp          # rbp = B base

    # B row stride in bytes
    movq   %r15, %r10
    salq   $3, %r10            # r10 = nj * 8

    # Store alpha and beta on stack
    movsd  %xmm0, (%rsp)       # alpha
    movsd  %xmm1, 8(%rsp)      # beta

    # Outer loop: for i = 0 .. ni-1
    xorl   %ecx, %ecx          # i = 0
.Li_loop:
    # Save i
    movq   %rcx, 16(%rsp)

    # Compute row pointers
    movq   %rcx, %rax
    imulq  %r15, %rax          # rax = i * nj
    leaq   (%r12, %rax, 8), %r8   # r8 = &C[i][0]

    movq   %rcx, %rax
    imulq  %rbx, %rax          # rax = i * nk
    leaq   (%r13, %rax, 8), %r9   # r9 = &A[i][0]

    # Set up j-loop counters
    movq   %r15, %rcx
    shrl   $2, %ecx            # vec iterations = nj / 4
    movq   %r15, %rdi
    andl   $3, %edi            # scalar remainder = nj % 4

    xorl   %edx, %edx          # column byte offset = 0

    # Vector j-loop: process 4 columns at a time
    testl  %ecx, %ecx
    je     .Lj_skip_vec
.Lj_vec:
    vxorpd %ymm0, %ymm0, %ymm0
    movq   %r9, %rax
    leaq   (%rbp, %rdx), %r11
    xorl   %esi, %esi          # k = 0

.Lk_vec:
    vbroadcastsd (%rax), %ymm1
    vmovupd  (%r11), %ymm2
    vmulpd   %ymm1, %ymm2, %ymm2
    vaddpd   %ymm0, %ymm2, %ymm0
    addq     $8, %rax
    addq     %r10, %r11
    incq     %rsi
    cmpq     %rbx, %rsi
    jl       .Lk_vec

    # C[i][col..col+3] = alpha * sum + beta * C[i][col..col+3]
    vmovupd  (%r8, %rdx), %ymm2       # ymm2 = old C
    vbroadcastsd (%rsp), %ymm1        # ymm1 = alpha
    vmulpd   %ymm1, %ymm0, %ymm1     # ymm1 = alpha * sum
    vbroadcastsd 8(%rsp), %ymm3      # ymm3 = beta
    vmulpd   %ymm3, %ymm2, %ymm3     # ymm3 = beta * C
    vaddpd   %ymm1, %ymm3, %ymm1     # ymm1 = alpha*sum + beta*C
    vmovupd  %ymm1, (%r8, %rdx)      # store result

    addq     $32, %rdx
    decl     %ecx
    jg       .Lj_vec
.Lj_skip_vec:

    # Scalar j-loop: handle remaining nj%4 columns
    testl  %edi, %edi
    je     .Lj_skip_scalar
.Lj_scalar:
    xorpd  %xmm0, %xmm0
    movq   %r9, %rax
    leaq   (%rbp, %rdx), %r11
    xorl   %esi, %esi

.Lk_scalar:
    movsd  (%rax), %xmm1
    movsd  (%r11), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  %xmm2, %xmm0
    addq   $8, %rax
    addq   %r10, %r11
    incq   %rsi
    cmpq   %rbx, %rsi
    jl     .Lk_scalar

    # C[i][col] = alpha * sum + beta * C[i][col]
    mulsd  (%rsp), %xmm0
    movsd  (%r8, %rdx), %xmm2
    mulsd  8(%rsp), %xmm2
    addsd  %xmm0, %xmm2
    movsd  %xmm2, (%r8, %rdx)

    addq   $8, %rdx
    decl   %edi
    jg     .Lj_scalar
.Lj_skip_scalar:

    # Next row
    movq   16(%rsp), %rcx
    incq   %rcx
    cmpq   %r14, %rcx
    jl     .Li_loop

    vzeroupper
    addq   $24, %rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret

    .size gemm, .-gemm
