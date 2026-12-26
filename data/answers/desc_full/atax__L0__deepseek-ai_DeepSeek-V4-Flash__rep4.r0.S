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

    // Zero out y[0..n-1]
    xorq %rax, %rax
    movq %r13, %rcx
    testq %rcx, %rcx
    jz 2f
1:  movsd $0.0, (%r8,%rax,8)
    incq %rax
    loop 1b
2:

    // Main loop over i = 0..m-1
    xorq %r11, %r11        // i counter
.Li_loop:
    cmpq %r12, %r11
    jge .Ldone

    // Compute tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    xorpd %xmm0, %xmm0     // accumulator
    xorq %r10, %r10        // j counter
    // base address: A + i*n + j
    imulq %r13, %r11, %rax  // i*n
    leaq (%r14,%rax,8), %rcx // A + i*n*8

.Lj_tmp:
    cmpq %r13, %r10
    jge .Ltmp_done
    vmovsd (%rcx,%r10,8), %xmm1
    vmovsd (%r15,%r10,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r10
    jmp .Lj_tmp

.Ltmp_done:
    vmovsd %xmm0, (%r9,%r11,8)   // store tmp[i]

    // Compute y[j] += A[i*n+j] * tmp[i], for j=0..n-1
    xorq %r10, %r10
.Lj_y:
    cmpq %r13, %r10
    jge .Lnext_i
    vmovsd (%rcx,%r10,8), %xmm1   // A[i*n+j]
    vmulsd %xmm1, %xmm0, %xmm2    // * tmp[i]
    vmovsd (%rbx,%r10,8), %xmm3
    vaddsd %xmm2, %xmm3, %xmm4
    vmovsd %xmm4, (%rbx,%r10,8)
    incq %r10
    jmp .Lj_y

.Lnext_i:
    incq %r11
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
