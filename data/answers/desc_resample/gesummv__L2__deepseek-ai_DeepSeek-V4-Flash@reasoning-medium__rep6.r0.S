.globl gesummv
.text
gesummv:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %r12          # n
    vmovsd %xmm0, %xmm14      # alpha
    vmovsd %xmm1, %xmm15      # beta
    movq %rcx, %rbx           # A
    movq %r8, %rbp            # B
    movq %r9, %rsi            # tmp (unused)
    # Load x and y from stack (after 6 pushes = 48 bytes)
    movq 56(%rsp), %r14       # x
    movq 64(%rsp), %r15       # y

    xorq %r13, %r13           # i = 0

.Lloop_i:
    # row offset = i * n
    movq %r13, %rax
    imulq %r12, %rax
    leaq (%rbx,%rax,8), %r8   # A[i]
    leaq (%rbp,%rax,8), %r9   # B[i]

    # scalar accumulators for remainder
    vxorpd %xmm7, %xmm7, %xmm7   # A_dot = 0
    vxorpd %xmm8, %xmm8, %xmm8   # B_dot = 0

    # vector count = n/4
    movq %r12, %rdx
    shrq $2, %rdx
    xorl %ecx, %ecx              # j = 0
    testq %rdx, %rdx
    je .Lskip_vector

    # zero vector accumulators
    vxorpd %ymm5, %ymm5, %ymm5   # accA
    vxorpd %ymm6, %ymm6, %ymm6   # accB

.Lvec_loop:
    vmovupd (%r14,%rcx,8), %ymm0  # x[j..j+3]
    vmovupd (%r8,%rcx,8), %ymm1   # A[i][j]
    vmovupd (%r9,%rcx,8), %ymm2   # B[i][j]
    vmulpd %ymm1, %ymm0, %ymm3    # A*x
    vaddpd %ymm3, %ymm5, %ymm5    # accA += A*x
    vmulpd %ymm2, %ymm0, %ymm4    # B*x
    vaddpd %ymm4, %ymm6, %ymm6    # accB += B*x
    addq $4, %rcx
    decq %rdx
    jnz .Lvec_loop

    # reduce accA vector to scalar
    vextractf128 $0, %ymm5, %xmm0
    vextractf128 $1, %ymm5, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm0, %xmm7, %xmm7

    # reduce accB vector to scalar
    vextractf128 $0, %ymm6, %xmm0
    vextractf128 $1, %ymm6, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm0, %xmm8, %xmm8

.Lskip_vector:
    # remainder loop (scalar)
    cmpq %r12, %rcx
    jge .Ldone_remainder
.Lrem_loop:
    vmovsd (%r14,%rcx,8), %xmm0
    vmovsd (%r8,%rcx,8), %xmm1
    vmovsd (%r9,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm7, %xmm7
    vmulsd %xmm2, %xmm0, %xmm2
    vaddsd %xmm2, %xmm8, %xmm8
    incq %rcx
    cmpq %r12, %rcx
    jl .Lrem_loop

.Ldone_remainder:
    # y[i] = alpha * A_dot + beta * B_dot
    vmulsd %xmm14, %xmm7, %xmm0
    vmulsd %xmm15, %xmm8, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%r13,8)

    incq %r13
    cmpq %r12, %r13
    jl .Lloop_i

    # Restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
