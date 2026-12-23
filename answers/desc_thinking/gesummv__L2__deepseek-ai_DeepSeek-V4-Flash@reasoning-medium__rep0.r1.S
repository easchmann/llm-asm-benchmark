    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # Allocate 16 bytes to store alpha and beta
    subq $16, %rsp

    # Store alpha and beta for later use
    vmovsd %xmm0, (%rsp)      # alpha
    vmovsd %xmm1, 8(%rsp)     # beta

    # Load arguments
    movq %rdi, %r12           # n
    movq %rsi, %r15           # A (rowA pointer)
    movq %rdx, %r14           # B (rowB pointer)
    movq %r8, %r13            # x
    movq 64(%rsp), %rbx       # y (original stack argument, after pushes and sub)

    # Outer loop over rows
    xorl %r8d, %r8d           # i = 0
.Louter_loop:
    cmpq %r8, %r12
    jge .Louter_end

    # Initialize inner loop
    xorl %r9d, %r9d           # j = 0
    vxorpd %ymm0, %ymm0, %ymm0   # sumA_vec = 0
    vxorpd %ymm1, %ymm1, %ymm1   # sumB_vec = 0

    # Process 4 elements at a time if possible
    movq %r12, %rax
    subq %r9, %rax
    cmpq $4, %rax
    jl .Lscalar_loop

.Lvector_loop:
    # Load x[j..j+3], A[i][j..j+3], B[i][j..j+3]
    vmovupd (%r13,%r9,8), %ymm2   # x[j..j+3]
    vmovupd (%r15,%r9,8), %ymm3   # A[i][j..j+3]
    vmovupd (%r14,%r9,8), %ymm4   # B[i][j..j+3]

    # sumA += x * A
    vmulpd %ymm2, %ymm3, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0

    # sumB += x * B
    vmulpd %ymm2, %ymm4, %ymm6
    vaddpd %ymm6, %ymm1, %ymm1

    addq $4, %r9
    movq %r12, %rax
    subq %r9, %rax
    cmpq $4, %rax
    jge .Lvector_loop

.Lscalar_loop:
    # Scalar remainder
    vxorpd %xmm5, %xmm5, %xmm5   # sumA_tail = 0
    vxorpd %xmm6, %xmm6, %xmm6   # sumB_tail = 0

    cmpq %r9, %r12
    jle .Lreduce

.Ltail_loop:
    vmovsd (%r13,%r9,8), %xmm7   # x[j]
    vmovsd (%r15,%r9,8), %xmm8   # A[i][j]
    vmovsd (%r14,%r9,8), %xmm9   # B[i][j]

    vmulsd %xmm7, %xmm8, %xmm8   # x * A
    vaddsd %xmm8, %xmm5, %xmm5   # sumA_tail +=
    vmulsd %xmm7, %xmm9, %xmm9   # x * B
    vaddsd %xmm9, %xmm6, %xmm6   # sumB_tail +=

    incq %r9
    cmpq %r12, %r9
    jl .Ltail_loop

.Lreduce:
    # Reduce ymm0 -> sumA
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm0, %xmm2, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm5, %xmm0, %xmm0    # add tail sumA

    # Reduce ymm1 -> sumB
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm1, %xmm3, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd %xmm6, %xmm1, %xmm1    # add tail sumB

    # y[i] = alpha * sumA + beta * sumB
    vmovsd (%rsp), %xmm2          # alpha
    vmovsd 8(%rsp), %xmm3         # beta
    vmulsd %xmm2, %xmm0, %xmm0    # alpha * sumA
    vmulsd %xmm3, %xmm1, %xmm1    # beta * sumB
    vaddsd %xmm1, %xmm0, %xmm0    # result
    vmovsd %xmm0, (%rbx,%r8,8)    # store y[i]

    # Advance row pointers by n*8 bytes
    leaq (%r15,%r12,8), %r15
    leaq (%r14,%r12,8), %r14

    incq %r8
    jmp .Louter_loop

.Louter_end:
    vzeroupper
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size gesummv, .-gesummv
