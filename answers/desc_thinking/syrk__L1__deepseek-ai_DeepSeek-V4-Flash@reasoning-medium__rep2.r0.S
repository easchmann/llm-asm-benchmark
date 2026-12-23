    .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp

    movq %rdi, %r12             # n
    movq %rsi, %r13             # m
    movq %rdx, %r14             # C
    movq %rcx, %r15             # A
    vmovsd %xmm0, 8(%rsp)       # alpha
    vmovsd %xmm1, 0(%rsp)       # beta

    leaq (,%r13,8), %r8         # A row stride in bytes = m*8
    leaq (,%r12,8), %r9         # C row stride in bytes = n*8

    movq %r13, %rbx
    andq $-4, %rbx              # vector_end = m rounded down to multiple of 4

    xorl %eax, %eax             # i = 0
    movq %r15, %rdi             # A_i = A
    movq %r14, %rsi             # C_i = C

.Louter:
    xorl %r11d, %r11d           # j = 0
    movq %r15, %rdx             # Aj = A
    movq %rsi, %rcx             # Cj = C_i

.Linner:
    vxorpd %ymm2, %ymm2, %ymm2  # vector accumulator = 0
    xorl %r10d, %r10d           # k = 0
    cmpq %rbx, %r10
    jae .Lvecdot_done

.Lvecdot:
    vmovupd (%rdi,%r10,8), %ymm0
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    addq $4, %r10
    cmpq %rbx, %r10
    jb .Lvecdot

.Lvecdot_done:
    vextractf128 $1, %ymm2, %xmm0
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    movq %rbx, %r10             # k = vector_end
    cmpq %r13, %r10
    jae .Ltail_done

.Ltail:
    vmovsd (%rdi,%r10,8), %xmm1
    vmovsd (%rdx,%r10,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r10
    cmpq %r13, %r10
    jb .Ltail

.Ltail_done:
    vmovsd (%rcx), %xmm1        # C[i][j]
    vmovsd 0(%rsp), %xmm2       # beta
    vmulsd %xmm1, %xmm2, %xmm1
    vmovsd 8(%rsp), %xmm2       # alpha
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rcx)

    addq %r8, %rdx              # Aj += A_stride
    addq $8, %rcx               # Cj++
    incq %r11                   # j++
    cmpq %rax, %r11
    jle .Linner

    incq %rax                   # i++
    addq %r8, %rdi              # A_i += A_stride
    addq %r9, %rsi              # C_i += C_stride
    cmpq %r12, %rax
    jl .Louter

.Ldone:
    vzeroupper
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size syrk, .-syrk
