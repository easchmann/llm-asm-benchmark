.text
.globl gemm
gemm:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Store alpha and beta
    vmovapd %xmm0, %xmm8        // alpha (scalar)
    vbroadcastsd %xmm1, %ymm9   // beta broadcast to all lanes

    // Save arguments in callee-saved registers
    movq %rdi, %r12        // ni
    movq %rsi, %r13        // nj
    movq %rdx, %r14        // nk
    movq %rcx, %r15        // C
    movq %r8, %rbx         // A
    movq %r9, %rbp         // B

    xorq %r8, %r8          // i = 0
    testq %r12, %r12
    je .Lend

.Louter_i:
    // C_row = C + i*nj
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r9
    // A_row = A + i*nk
    movq %r8, %rcx
    imulq %r14, %rcx
    leaq (%rbx,%rcx,8), %rdx

    // Number of j handled by vector loop (multiple of 4)
    movq %r13, %rax
    andq $-4, %rax
    movq %rax, %r10

    xorq %r11, %r11          // j = 0
    cmpq %r10, %r11
    jge .Ltail

.Lloop_j_vector:
    // Load C[j..j+3] and scale by beta
    vmovupd (%r9, %r11, 8), %ymm0
    vmulpd %ymm9, %ymm0, %ymm0

    // k loop
    xorq %rcx, %rcx          // k = 0
.Lloop_k_vector:
    cmpq %r14, %rcx
    jge .Lstore_vector

    // a = alpha * A[i][k]
    vmovsd (%rdx, %rcx, 8), %xmm1
    vmulsd %xmm8, %xmm1, %xmm1
    vbroadcastsd %xmm1, %ymm1

    // Load B[k][j..j+3] and accumulate
    movq %rcx, %rax
    imulq %r13, %rax          // k*nj
    leaq (%rbp,%rax,8), %rsi
    vmovupd (%rsi,%r11,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    incq %rcx
    jmp .Lloop_k_vector

.Lstore_vector:
    vmovupd %ymm0, (%r9, %r11, 8)
    addq $4, %r11
    cmpq %r10, %r11
    jl .Lloop_j_vector

.Ltail:
    cmpq %r13, %r11
    jge .Lnext_i

.Lloop_j_tail:
    // Scalar loop for remaining j
    vxorpd %xmm0, %xmm0, %xmm0   // sum = 0
    xorq %rcx, %rcx              // k = 0
.Lloop_k_tail:
    cmpq %r14, %rcx
    jge .Lstore_scalar_tail

    vmovsd (%rdx, %rcx, 8), %xmm1 // A[i][k]
    movq %rcx, %rax
    imulq %r13, %rax              // k*nj
    leaq (%rbp,%rax,8), %rsi
    vmovsd (%rsi,%r11,8), %xmm2   // B[k][j]
    vmulsd %xmm2, %xmm1, %xmm1    // a*b
    vaddsd %xmm1, %xmm0, %xmm0    // sum += a*b

    incq %rcx
    jmp .Lloop_k_tail

.Lstore_scalar_tail:
    vmovsd (%r9, %r11, 8), %xmm1  // C[j]
    vmulsd %xmm9, %xmm1, %xmm1    // beta*C
    vmulsd %xmm8, %xmm0, %xmm0    // alpha*sum
    vaddsd %xmm1, %xmm0, %xmm0    // final
    vmovsd %xmm0, (%r9, %r11, 8)  // store C[j]

    incq %r11
    cmpq %r13, %r11
    jl .Lloop_j_tail

.Lnext_i:
    incq %r8
    cmpq %r12, %r8
    jl .Louter_i

.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    vzeroupper
    ret
