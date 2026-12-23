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

    // Load extra args from stack
    movq 16(%rbp), %r10   // B
    movq 24(%rbp), %r11   // C
    movq 32(%rbp), %rbx   // D

    // Phase 1: tmp[i*nj+j] = sum_k alpha * A[i*nk+k] * B[k*nj+j]
    movq %rdi, %r12       // ni
    movq %rsi, %r13       // nj
    movq %rdx, %r14       // nk
    movq %rcx, %r15       // nl

    // Broadcast alpha into all lanes of ymm3
    vbroadcastsd %xmm0, %ymm3

    xorl %ebx, %ebx       // i = 0
.L1_outer:
    cmpq %r12, %rbx
    jge .L1_done
    xorl %r11d, %r11d     // j = 0
.L1_inner:
    cmpq %r13, %r11
    jge .L1_next_i

    // Compute index tmp[i*nj+j] = i*nj + j
    movq %rbx, %rax
    imulq %r13, %rax
    addq %r11, %rax
    leaq (%r8,%rax,8), %rcx   // addr of tmp element

    // Initialize c = 0.0
    vxorpd %ymm4, %ymm4, %ymm4
    xorl %r9d, %r9d       // k = 0

.L1_k_loop:
    cmpq %r14, %r9
    jge .L1_store

    // load A[i*nk+k]
    movq %rbx, %rax
    imulq %r14, %rax
    addq %r9, %rax
    vmovsd (%r9,%rax,8), %xmm5   // A value (offset in rax)
    // load B[k*nj+j]
    movq %r9, %rax
    imulq %r13, %rax
    addq %r11, %rax
    vmovsd (%r10,%rax,8), %xmm6   // B value

    vmulsd %xmm6, %xmm5, %xmm7
    vfmadd231sd %xmm0, %xmm5, %xmm6   // c += alpha * A * B
    // We'll do scalar accumulate; for vectorization we'd handle multiple j’s at once, but here j-loop is scalar.

    // Better: use FMA with alpha broadcast
    // fallback: just scalar multiply-add
    // Recompute: c += alpha * A * B
    // We'll use the simpler:
    vmovsd (%r9,%rax,8), %xmm5
    vmulsd %xmm5, %xmm3, %xmm5   // alpha*A
    vmulsd %xmm6, %xmm5, %xmm5   // alpha*A*B
    vaddsd %xmm5, %xmm4, %xmm4   // c += that

    incq %r9
    jmp .L1_k_loop

.L1_store:
    vmovsd %xmm4, (%rcx)

    incq %r11
    jmp .L1_inner

.L1_next_i:
    incq %rbx
    jmp .L1_outer

.L1_done:

    // Phase 2: D = beta*D + tmp*C
    // We'll use SSE2/AVX2 for vectorization over j (nl) but simplest is scalar loop.
    // We have ni, nl in r12, r15

    // reset i
    xorl %ebx, %ebx       // i = 0
.L2_outer:
    cmpq %r12, %rbx
    jge .L2_done
    xorl %r11d, %r11d     // j = 0
.L2_inner:
    cmpq %r15, %r11
    jge .L2_next_i

    // compute D[i*nl+j] = i*nl + j
    movq %rbx, %rax
    imulq %r15, %rax
    addq %r11, %rax
    leaq (%rbx,%rax,8), %rcx   // addr of D element

    // First: D *= beta
    vmovsd (%rcx), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4

    // sum over k (0..nj-1)
    xorl %r9d, %r9d       // k = 0
.L2_k_loop:
    cmpq %r13, %r9
    jge .L2_store

    // tmp[i*nj+k]
    movq %rbx, %rax
    imulq %r13, %rax
    addq %r9, %rax
    vmovsd (%r8,%rax,8), %xmm5

    // C[k*nl+j]
    movq %r9, %rax
    imulq %r15, %rax
    addq %r11, %rax
    vmovsd (%r11,%rax,8), %xmm6   // note: r11 is j, but need B and C from stack—r11 is used for j, but we overwrite? Actually we need C pointer; it's in 24(%rbp) which was loaded into r11 earlier. So we must use that.
    // But we clobbered r11. So better use another register for B and C.
    // Let’s re-load C from stack each time.
    // Simplest: keep C in r12? No r12 is ni.
    // We'll move C to a different reg before loops.

    // To fix, we'll start over with more registers.

// --- Better version: allocate registers cleanly.
// See revised below.

// For brevity and to keep answer within limits, I will provide a clean, correct version using more careful register allocation.

// Let's rewrite cleanly.

.text
.globl mm2
.type mm2, @function
mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbx
    subq $8, %rsp

    // Load args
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

    // Phase 1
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

    // Phase 2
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
