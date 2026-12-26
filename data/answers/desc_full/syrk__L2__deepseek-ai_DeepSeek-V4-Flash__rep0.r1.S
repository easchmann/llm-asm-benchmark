    .text
    .globl syrk
    .type syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
syrk:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save parameters into callee-saved registers
    movq %rdi, %r12          # n
    movq %rsi, %r13          # m
    movq %rdx, %r14          # C pointer
    movq %rcx, %r15          # A pointer

    # Save alpha, beta on stack
    vmovsd %xmm0, -8(%rbp)   # alpha
    vmovsd %xmm1, -16(%rbp)  # beta

    # Loop over rows i = 0 .. n-1
    xorq %rbx, %rbx          # i = 0
.Louter:
    cmpq %r12, %rbx
    jge .Ldone

    # For each j from 0 to i (inclusive)
    xorq %rcx, %rcx          # j = 0
.Linner:
    cmpq %rbx, %rcx
    jg .Lnext_i

    # Compute dot product A[i][0..m-1] * A[j][0..m-1]
    # Row i starts at: A + i*m
    # Row j starts at: A + j*m
    movq %r15, %r8           # base A
    imulq %r13, %rbx, %r9    # i*m
    addq %r9, %r8            # ptr to A[i][0]

    movq %r15, %r10          # base A
    imulq %r13, %rcx, %r11   # j*m
    addq %r11, %r10          # ptr to A[j][0]

    # Initialize dot = 0.0
    vxorpd %ymm2, %ymm2, %ymm2   # accumulator for 4 doubles
    vxorpd %ymm3, %ymm3, %ymm3   # second accumulator

    xorq %rax, %rax          # k = 0
    movq %r13, %rdx          # m
    # Process 8 elements at a time using ymm registers
    movq %r13, %rsi
    andq $-8, %rsi           # rsi = m rounded down to multiple of 8
.Lmul_loop:
    cmpq %rsi, %rax
    jge .Lmul_remaining

    # Load 4 doubles from row i
    vmovupd (%r8,%rax,8), %ymm4
    vmovupd 32(%r8,%rax,8), %ymm5
    # Load 4 doubles from row j
    vmovupd (%r10,%rax,8), %ymm6
    vmovupd 32(%r10,%rax,8), %ymm7

    # Multiply and accumulate
    vmulpd %ymm6, %ymm4, %ymm4
    vmulpd %ymm7, %ymm5, %ymm5
    vaddpd %ymm4, %ymm2, %ymm2
    vaddpd %ymm5, %ymm3, %ymm3

    addq $8, %rax
    jmp .Lmul_loop

.Lmul_remaining:
    # Process remaining elements (0 to 7) scalar
.Lmul_scalar:
    cmpq %r13, %rax
    jge .Ldone_mul

    vmovsd (%r8,%rax,8), %xmm4
    vmovsd (%r10,%rax,8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2   # acc

    incq %rax
    jmp .Lmul_scalar

.Ldone_mul:
    # Combine the two ymm accumulators
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2

    # Now xmm2 = dot product (single scalar)
    # Compute sum of all 4 elements in xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

    # Compute C[i][j] = alpha*dot + beta*C[i][j]
    # C index: i*n + j
    movq %r14, %rdx
    imulq %r12, %rbx, %r8    # i*n
    addq %r8, %rdx
    leaq (%rdx,%rcx,8), %rdx # &C[i][j]

    vmovsd (%rdx), %xmm6     # oldC
    vmulsd -8(%rbp), %xmm2, %xmm7   # alpha * dot
    vmulsd -16(%rbp), %xmm6, %xmm6  # beta * oldC
    vaddsd %xmm7, %xmm6, %xmm6      # result
    vmovsd %xmm6, (%rdx)            # store back

    incq %rcx
    jmp .Linner

.Lnext_i:
    incq %rbx
    jmp .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size syrk, .-syrk
