.text
.globl gesummv
.type gesummv, @function

gesummv:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp

    # Save alpha and beta
    movsd %xmm0, -48(%rbp)     # alpha
    movsd %xmm1, -56(%rbp)     # beta

    movq %rdi, %r12              # r12 = n
    xorq %r13, %r13              # i = 0

.Louter:
    # row byte offset = i * n * 8
    movq %r13, %rax
    imulq %r12, %rax
    leaq 0(,%rax,8), %rax

    leaq (%rsi,%rax), %rbx       # rbx = &A[i*n]
    leaq (%rdx,%rax), %r14       # r14 = &B[i*n]

    # Zero 256-bit accumulators
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

    # Vectorized inner loop (4 doubles per iteration)
    movq %r12, %r15
    andq $-4, %r15               # r15 = n & ~3

    xorq %rax, %rax              # element offset = 0

.Linner:
    testq %r15, %r15
    je .Lremainder
    vmovupd (%rbx,%rax,8), %ymm2
    vmovupd (%r14,%rax,8), %ymm3
    vmovupd (%r8,%rax,8), %ymm4
    vmulpd %ymm4, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    addq $4, %rax
    subq $4, %r15
    jmp .Linner

.Lremainder:
    # Handle 0-3 remaining scalar elements
    movq %r12, %rcx
    andq $3, %rcx                # rcx = n % 4

.Lrem:
    testq %rcx, %rcx
    je .Lreduce
    movsd (%rbx,%rax,8), %xmm2
    movsd (%r14,%rax,8), %xmm3
    movsd (%r8,%rax,8), %xmm4
    mulsd %xmm4, %xmm2
    addsd %xmm2, %xmm0
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm1
    incq %rax
    decq %rcx
    jmp .Lrem

.Lreduce:
    # Horizontal sum of ymm0 -> dot_A in xmm2
    vextractf128 $1, %ymm0, %ymm2
    addpd %xmm0, %xmm2
    movapd %xmm2, %xmm3
    pslldq $16, %xmm3
    addpd %xmm2, %xmm3
    movhlps %xmm3, %xmm3
    addsd %xmm3, %xmm2          # xmm2[0] = dot_A

    # Horizontal sum of ymm1 -> dot_B in xmm4
    vextractf128 $1, %ymm1, %ymm4
    addpd %xmm1, %xmm4
    movapd %xmm4, %xmm5
    pslldq $16, %xmm5
    addpd %xmm4, %xmm5
    movhlps %xmm5, %xmm5
    addsd %xmm5, %xmm4          # xmm4[0] = dot_B

    # y[i] = alpha * dot_A + beta * dot_B
    movsd -48(%rbp), %xmm5      # alpha
    movsd -56(%rbp), %xmm0      # beta
    mulsd %xmm5, %xmm2          # alpha * dot_A
    mulsd %xmm0, %xmm4          # beta * dot_B
    addsd %xmm4, %xmm2          # sum

    movsd %xmm2, (%r9,%r13,8)  # y[i] = result

    incq %r13
    cmpq %r12, %r13
    jl .Louter

    # Epilogue
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
