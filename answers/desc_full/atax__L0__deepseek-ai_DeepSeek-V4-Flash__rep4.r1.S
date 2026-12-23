    .text
    .globl atax
    .type atax, @function

// void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
// rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

atax:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    // Save arguments
    movq %rdi, %r12        // m
    movq %rsi, %r13        // n
    movq %rdx, %r14        // A
    movq %rcx, %r15        // x
    movq %r8, %rbx         // y
    movq %r9, %r11         // tmp (keep for later)

    // Zero out y[0..n-1] using SSE2
    xorq %rax, %rax
    movq %r13, %rcx
    testq %rcx, %rcx
    jz 2f
1:  
    pxor %xmm0, %xmm0       // zero
    movsd %xmm0, (%r8,%rax,8)
    incq %rax
    loop 1b
2:

    // Main loop over i = 0..m-1
    xorq %r10, %r10        // i counter
.Li_loop:
    cmpq %r12, %r10
    jge .Ldone

    // Compute tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    xorpd %xmm0, %xmm0     // accumulator
    xorq %rcx, %rcx        // j counter
    // base address: A + i*n*8
    movq %r10, %rax
    imulq %r13, %rax       // i*n
    leaq (%r14,%rax,8), %rdx // A + i*n*8

.Lj_tmp:
    cmpq %r13, %rcx
    jge .Ltmp_done
    vmovsd (%rdx,%rcx,8), %xmm1
    vmovsd (%r15,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rcx
    jmp .Lj_tmp

.Ltmp_done:
    vmovsd %xmm0, (%r11,%r10,8)   // store tmp[i]

    // Compute y[j] += A[i*n+j] * tmp[i], for j=0..n-1
    xorq %rcx, %rcx
.Lj_y:
    cmpq %r13, %rcx
    jge .Lnext_i
    vmovsd (%rdx,%rcx,8), %xmm1   // A[i*n+j]
    vmulsd %xmm1, %xmm0, %xmm2    // * tmp[i]
    vmovsd (%rbx,%rcx,8), %xmm3
    vaddsd %xmm2, %xmm3, %xmm4
    vmovsd %xmm4, (%rbx,%rcx,8)
    incq %rcx
    jmp .Lj_y

.Lnext_i:
    incq %r10
    jmp .Li_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size atax, .-atax
