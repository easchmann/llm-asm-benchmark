    .text
    .globl gemver
    .type gemver, @function
gemver:
    // Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $96, %rsp

    // Save all arguments to local stack slots
    movq %rdi, -48(%rbp)     // n
    movq %rsi, -56(%rbp)     // A
    movq %rdx, -64(%rbp)     // u1
    movq %rcx, -72(%rbp)     // v1
    movq %r8, -80(%rbp)      // u2
    movq %r9, -88(%rbp)      // v2
    movsd %xmm0, -96(%rbp)   // alpha
    movsd %xmm1, -104(%rbp)  // beta

    // Stack arguments
    movq 16(%rbp), %rax
    movq %rax, -112(%rbp)    // w
    movq 24(%rbp), %rax
    movq %rax, -120(%rbp)    // x
    movq 32(%rbp), %rax
    movq %rax, -128(%rbp)    // y
    movq 40(%rbp), %rax
    movq %rax, -136(%rbp)    // z

    // Load key arguments into callee-saved registers
    movq -48(%rbp), %rbx     // n
    movq -56(%rbp), %r12     // A
    movq -64(%rbp), %r13     // u1
    movq -72(%rbp), %r14     // v1
    movq -80(%rbp), %r15     // u2

    // Step 1: A = A + u1*v1^T + u2*v2^T
    xorq %r8, %r8            // i = 0
.L1_outer:
    cmpq %rbx, %r8
    jge .L1_done
    movsd (%r13,%r8,8), %xmm2   // u1[i]
    movsd (%r15,%r8,8), %xmm3   // u2[i]
    movq %r8, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %r9      // row = A + i*n
    xorq %rcx, %rcx              // j = 0
.L1_inner:
    cmpq %rbx, %rcx
    jge .L1_inner_done
    movsd (%r14,%rcx,8), %xmm0   // v1[j]
    movq -88(%rbp), %rdx
    movsd (%rdx,%rcx,8), %xmm1   // v2[j]
    mulsd %xmm2, %xmm0
    mulsd %xmm3, %xmm1
    addsd %xmm1, %xmm0
    addsd (%r9,%rcx,8), %xmm0
    movsd %xmm0, (%r9,%rcx,8)
    incq %rcx
    jmp .L1_inner
.L1_inner_done:
    incq %r8
    jmp .L1_outer
.L1_done:

    // Step 2: x = x + beta * A^T * y + z
    xorq %r8, %r8            // i = 0
.L2_outer:
    cmpq %rbx, %r8
    jge .L2_done
    xorpd %xmm4, %xmm4       // sum = 0
    leaq (%r12,%r8,8), %r9   // A + i (column 0, row i)
    movq -128(%rbp), %r10    // y
    xorq %rcx, %rcx          // j = 0
.L2_inner:
    cmpq %rbx, %rcx
    jge .L2_inner_done
    movsd (%r9), %xmm0
    mulsd (%r10,%rcx,8), %xmm0
    addsd %xmm0, %xmm4
    leaq (%r9,%rbx,8), %r9   // move to next row
    incq %rcx
    jmp .L2_inner
.L2_inner_done:
    movsd -104(%rbp), %xmm0  // beta
    mulsd %xmm4, %xmm0
    movq -120(%rbp), %rax    // x
    movsd (%rax,%r8,8), %xmm1
    addsd %xmm0, %xmm1
    movq -136(%rbp), %rdx    // z
    addsd (%rdx,%r8,8), %xmm1
    movsd %xmm1, (%rax,%r8,8)
    incq %r8
    jmp .L2_outer
.L2_done:

    // Step 3: w = w + alpha * A * x
    xorq %r8, %r8            // i = 0
.L3_outer:
    cmpq %rbx, %r8
    jge .L3_done
    movq %r8, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %r9  // row = A + i*n
    xorpd %xmm4, %xmm4       // sum = 0
    movq -120(%rbp), %r10    // x
    xorq %rcx, %rcx          // j = 0
.L3_inner:
    cmpq %rbx, %rcx
    jge .L3_inner_done
    movsd (%r9,%rcx,8), %xmm0
    mulsd (%r10,%rcx,8), %xmm0
    addsd %xmm0, %xmm4
    incq %rcx
    jmp .L3_inner
.L3_inner_done:
    movsd -96(%rbp), %xmm0   // alpha
    mulsd %xmm4, %xmm0
    movq -112(%rbp), %rdx    // w
    movsd (%rdx,%r8,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%rdx,%r8,8)
    incq %r8
    jmp .L3_outer
.L3_done:

    // Epilogue
    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size gemver, .-gemver
