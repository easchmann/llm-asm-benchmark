    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp
    movq %rdx, 0(%rsp)       # save nk

    imulq $8, %rsi, %r10     # nj*8
    imulq $8, %rdx, %r11     # nk*8
    vbroadcastsd %xmm0, %ymm8
    vbroadcastsd %xmm1, %ymm9

    xorq %r12, %r12          # i
.Li:
    movq %rcx, %r13          # C_row
    movq %r12, %rax
    imulq %r10, %rax
    addq %rax, %r13
    movq %r8, %r14           # A_row
    movq %r12, %rax
    imulq %r11, %rax
    addq %rax, %r14

    xorq %r15, %r15          # j
.Lj:
    vxorpd %xmm7, %xmm7, %xmm7
    xorq %rbx, %rbx          # k
.Lk:
    movsd (%r14,%rbx,8), %xmm0
    movq %r9, %rax
    movq %rbx, %rdx
    imulq %rsi, %rdx         # k*nj
    addq %r15, %rdx
    imulq $8, %rdx, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm1
    mulsd %xmm0, %xmm1
    addsd %xmm1, %xmm7
    incq %rbx
    cmpq 0(%rsp), %rbx
    jl .Lk

    # C[i][j] = beta * C[i][j] + alpha * sum
    movsd (%r13,%r15,8), %xmm0
    mulsd %xmm9, %xmm0        # beta * C
    vxorpd %xmm1, %xmm1, %xmm1
    vcvtsd2ss %xmm8, %xmm1, %xmm1  # (but we need double) better: use vfmadd
    # Actually we'll use scalar FP: compute alpha*sum then add.
    # For simplicity:
    mulsd %xmm8, %xmm7        # alpha * sum
    addsd %xmm7, %xmm0        # +=
    movsd %xmm0, (%r13,%r15,8)

    incq %r15
    cmpq %rsi, %r15
    jl .Lj

    incq %r12
    cmpq %rdi, %r12
    jl .Li

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gemm, .-gemm
