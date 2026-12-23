.text
.globl mm2
.type mm2, @function

// void mm2(
//   long ni,       // rdi
//   long nj,       // rsi
//   long nk,       // rdx
//   long nl,       // rcx
//   double alpha,  // xmm0
//   double beta,   // xmm1
//   double *tmp,   // r8
//   const double *A, // r9
//   const double *B, // stack arg at 8(%rsp)
//   const double *C, // stack arg at 16(%rsp)
//   double *D       // stack arg at 24(%rsp)
// )

mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbx
    subq $8, %rsp

    // Load arguments
    movq %rdi, %r12    // ni
    movq %rsi, %r13    // nj
    movq %rdx, %r14    // nk
    movq %rcx, %r15    // nl
    movq %r8, %rbx     // tmp
    movq %r9, %r10     // A
    movq 16(%rbp), %r11  // B
    movq 24(%rbp), %rcx  // C
    movq 32(%rbp), %rdx  // D

    vbroadcastsd %xmm0, %ymm3   // alpha broadcast
    vmovapd %xmm1, %xmm2        // beta

    // Phase 1: tmp[i*nj+j] = sum_k alpha * A[i*nk+k] * B[k*nj+j]
    xorl %r9d, %r9d     // i = 0
.L1i:
    cmpq %r12, %r9
    jge .L1end
    xorl %r8d, %r8d     // j = 0
.L1j:
    cmpq %r13, %r8
    jge .L1nexti
    // index = i*nj + j
    movq %r9, %rax
    imulq %r13, %rax
    addq %r8, %rax
    leaq (%rbx,%rax,8), %rsi   // addr tmp[i][j]
    vxorpd %xmm4, %xmm4, %xmm4 // sum = 0
    xorl %edi, %edi     // k = 0
.L1k:
    cmpq %r14, %rdi
    jge .L1store
    // A[i*nk+k]
    movq %r9, %rax
    imulq %r14, %rax
    addq %rdi, %rax
    vmovsd (%r10,%rax,8), %xmm5
    // B[k*nj+j]
    movq %rdi, %rax
    imulq %r13, %rax
    addq %r8, %rax
    vmovsd (%r11,%rax,8), %xmm6
    vmulsd %xmm5, %xmm3, %xmm7   // alpha * A
    vmulsd %xmm6, %xmm7, %xmm7   // alpha*A*B
    vaddsd %xmm7, %xmm4, %xmm4
    incq %rdi
    jmp .L1k
.L1store:
    vmovsd %xmm4, (%rsi)
    incq %r8
    jmp .L1j
.L1nexti:
    incq %r9
    jmp .L1i
.L1end:

    // Phase 2: D = beta*D + tmp*C
    xorl %r9d, %r9d     // i = 0
.L2i:
    cmpq %r12, %r9
    jge .L2end
    xorl %r8d, %r8d     // j = 0
.L2j:
    cmpq %r15, %r8
    jge .L2nexti
    // D[i*nl+j] = i*nl + j
    movq %r9, %rax
    imulq %r15, %rax
    addq %r8, %rax
    leaq (%rdx,%rax,8), %rsi   // addr D[i][j]

    vmovsd (%rsi), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4 // *= beta
    xorl %edi, %edi     // k = 0
.L2k:
    cmpq %r13, %rdi
    jge .L2store
    // tmp[i*nj+k]
    movq %r9, %rax
    imulq %r13, %rax
    addq %rdi, %rax
    vmovsd (%rbx,%rax,8), %xmm5
    // C[k*nl+j]
    movq %rdi, %rax
    imulq %r15, %rax
    addq %r8, %rax
    vmovsd (%rcx,%rax,8), %xmm6
    vmulsd %xmm6, %xmm5, %xmm7
    vaddsd %xmm7, %xmm4, %xmm4
    incq %rdi
    jmp .L2k
.L2store:
    vmovsd %xmm4, (%rsi)
    incq %r8
    jmp .L2j
.L2nexti:
    incq %r9
    jmp .L2i
.L2end:

    addq $8, %rsp
    popq %rbx
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret
.size mm2, .-mm2
