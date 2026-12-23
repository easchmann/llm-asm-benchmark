.globl mm2
mm2:
    // Arguments:
    // rdi = ni, rsi = nj, rdx = nk, rcx = nl
    // xmm0 = alpha, xmm1 = beta
    // r8 = tmp, r9 = A
    // stack (0+rsp) = B, (8+rsp) = C, (16+rsp) = D

    // Prologue
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Adjust stack to 64-byte alignment and create scratch space
    subq $96, %rsp

    // Save arguments
    movq %rdi, 24(%rsp)    // ni
    movq %rsi, 32(%rsp)    // nj
    movq %rdx, 40(%rsp)    // nk
    movq %rcx, 48(%rsp)    // nl
    movq %r8,  56(%rsp)    // tmp
    movq %r9,  64(%rsp)    // A

    // Load stack arguments (after 6 pops + sub $96 = 6*8+96 = 144 bytes from original rsp)
    movq 144(%rsp), %rdi
    movq %rdi, 72(%rsp)    // B
    movq 152(%rsp), %rdi
    movq %rdi, 80(%rsp)    // C
    movq 160(%rsp), %rdi
    movq %rdi, 88(%rsp)    // D

    // Save alpha and beta
    vmovsd %xmm0, 0(%rsp)  // alpha
    vmovsd %xmm1, 8(%rsp)  // beta

    // ==========================================
    // Loop 1: tmp = alpha * (A * B)
    // for i in 0..ni-1:
    //   for j in 0..nj-1:
    //     sum = 0
    //     for k in 0..nk-1:
    //       sum += alpha * A[i*nk+k] * B[k*nj+j]
    //     tmp[i*nj+j] = sum
    // ==========================================

    movq 24(%rsp), %rbx    // rbx = ni
    movq 32(%rsp), %rbp    // rbp = nj
    movq 40(%rsp), %r12    // r12 = nk

    testq %rbx, %rbx
    jz done_l1

    xorq %r13, %r13        // i = 0
l1_i:
    cmpq %rbx, %r13
    jge done_l1

    // Compute base pointers
    // A base for row i: A + i*nk*8
    movq %r13, %rax
    imulq %r12, %rax
    leaq (,%rax,8), %r14
    addq 64(%rsp), %r14    // r14 = &A[i*nk]

    // tmp base for row i: tmp + i*nj*8
    movq %r13, %rax
    imulq %rbp, %rax
    leaq (,%rax,8), %r15
    addq 56(%rsp), %r15    // r15 = &tmp[i*nj]

    movq 72(%rsp), %rdi    // rdi = B

    xorq %rsi, %rsi        // j = 0
l1_j:
    cmpq %rbp, %rsi
    jge l1_i_next

    // k loop
    vxorpd %xmm2, %xmm2, %xmm2  // sum = 0.0

    testq %r12, %r12
    jz l1_store

    movq %r14, %rdx        // a_ptr = &A[i*nk]
    movq %rdi, %rcx        // b_ptr = B + j*8
    movq %r12, %r8         // k counter

l1_k:
    vmovsd (%rdx), %xmm3
    vmulsd 0(%rsp), %xmm3, %xmm3  // alpha * A[i*nk+k]
    vmulsd (%rcx), %xmm3, %xmm3  // * B[k*nj+j]
    vaddsd %xmm2, %xmm3, %xmm2   // sum += ...

    addq $8, %rdx
    addq %rbp, %rcx
    addq %rbp, %rcx
    addq %rbp, %rcx
    addq %rbp, %rcx
    addq %rbp, %rcx
    addq %rbp, %rcx
    addq %rbp, %rcx
    addq %rbp, %rcx         // rcx += nj*8

    decq %r8
    jnz l1_k

l1_store:
    vmovsd %xmm2, (%r15)   // tmp[i*nj+j] = sum

    addq $8, %r15
    addq $8, %rdi           // advance B pointer for next j

    incq %rsi
    jmp l1_j

l1_i_next:
    incq %r13
    jmp l1_i

done_l1:

    // ==========================================
    // Loop 2: D = beta * D + tmp * C
    // for i in 0..ni-1:
    //   for j in 0..nl-1:
    //     D[i*nl+j] *= beta
    //     for k in 0..nj-1:
    //       D[i*nl+j] += tmp[i*nj+k] * C[k*nl+j]
    // ==========================================

    movq 48(%rsp), %r12    // r12 = nl

    movq 24(%rsp), %rbx    // rbx = ni
    movq 32(%rsp), %rbp    // rbp = nj

    testq %rbx, %rbx
    jz done

    xorq %r13, %r13        // i = 0
l2_i:
    cmpq %rbx, %r13
    jge done

    // tmp base for row i
    movq %r13, %rax
    imulq %rbp, %rax
    leaq (,%rax,8), %r15
    addq 56(%rsp), %r15    // r15 = &tmp[i*nj]

    // D base for row i
    movq %r13, %rax
    imulq %r12, %rax
    leaq (,%rax,8), %r14
    addq 88(%rsp), %r14    // r14 = &D[i*nl]

    movq 80(%rsp), %rdi    // rdi = C

    xorq %rsi, %rsi        // j = 0
l2_j:
    cmpq %r12, %rsi
    jge l2_i_next

    // D[i*nl+j] *= beta
    vmovsd (%r14), %xmm0
    vmulsd 8(%rsp), %xmm0, %xmm0  // beta * D[i*nl+j]
    vmovsd %xmm0, (%r14)

    // k loop: accumulate tmp[i*nj+k] * C[k*nl+j]
    testq %rbp, %rbp
    jz l2_j_next

    movq %r15, %rdx        // t_ptr = &tmp[i*nj]
    movq %rdi, %rcx        // c_ptr = C + j*8
    movq %rbp, %r8         // k counter

l2_k:
    vmovsd (%rdx), %xmm1
    vmulsd (%rcx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    addq $8, %rdx
    addq %r12, %rcx
    addq %r12, %rcx
    addq %r12, %rcx
    addq %r12, %rcx
    addq %r12, %rcx
    addq %r12, %rcx
    addq %r12, %rcx
    addq %r12, %rcx         // rcx += nl*8

    decq %r8
    jnz l2_k

    vmovsd %xmm0, (%r14)   // store D[i*nl+j]

l2_j_next:
    addq $8, %r14
    addq $8, %rdi

    incq %rsi
    jmp l2_j

l2_i_next:
    incq %r13
    jmp l2_i

done:
    // Epilogue
    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
