    .text
    .globl gemver
    .type gemver, @function
gemver:
    // prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    // save arguments in callee-saved registers / stack slots
    movq %rdi, %rbx          // n
    movq %rsi, %r12          // A
    movq %rdx, %r13          // u1
    movq %rcx, %r14          // v1
    movq %r8, %r15           // u2
    movq %r9, -24(%rbp)      // v2
    movsd %xmm0, -32(%rbp)   // alpha
    movsd %xmm1, -40(%rbp)   // beta

    // Step 1: A = A + u1*v1^T + u2*v2^T
    xorq %r8, %r8            // i = 0
.L1_outer:
    cmpq %rbx, %r8
    jge .L1_done

    // load u1[i], u2[i]
    movq %r13, %rax
    movsd (%rax,%r8,8), %xmm2
    movq %r15, %rax
    movsd (%rax,%r8,8), %xmm3

    // row_ptr = A + i*n
    movq %r8, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %r9

    xorq %rcx, %rcx          // j = 0
.L1_inner:
    cmpq %rbx, %rcx
    jge .L1_inner_done

    // load v1[j] and v2[j]
    movq %r14, %rax
    movsd (%rax,%rcx,8), %xmm0
    movq -24(%rbp), %rdx
    movsd (%rdx,%rcx,8), %xmm1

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
    movq 32(%rbp), %r10      // y
    movq 24(%rbp), %r11      // x
    movq 40(%rbp), %r9       // z
    xorq %r8, %r8            // i = 0
.L2_outer:
    cmpq %rbx, %r8
    jge .L2_done

    // column start = A + i   (element offset)
    leaq (%r12,%r8,8), %r15
    movq %r10, %r13          // y pointer
    xorpd %xmm4, %xmm4       // sum = 0
    xorq %rcx, %rcx          // j = 0
.L2_inner:
    cmpq %rbx, %rcx
    jge .L2_inner_done

    movsd (%r15), %xmm0
    mulsd (%r13), %xmm0
    addsd %xmm0, %xmm4
    leaq (%r15,%rbx,8), %r15 // advance to next row
    addq $8, %r13            // y++
    incq %rcx
    jmp .L2_inner
.L2_inner_done:
    movsd -40(%rbp), %xmm0   // beta
    mulsd %xmm4, %xmm0
    movsd (%r11,%r8,8), %xmm1
    addsd %xmm0, %xmm1
    addsd (%r9,%r8,8), %xmm1
    movsd %xmm1, (%r11,%r8,8)

    incq %r8
    jmp .L2_outer
.L2_done:

    // Step 3: w = w + alpha * A * x
    movq 16(%rbp), %r10      // w
    movq %r11, %r13          // x (from previous)
    xorq %r8, %r8            // i = 0
.L3_outer:
    cmpq %rbx, %r8
    jge .L3_done

    // row_ptr = A + i*n
    movq %r8, %rax
    imulq %rbx, %rax
    leaq (%r12,%rax,8), %r15

    xorpd %xmm4, %xmm4       // sum = 0
    xorq %rcx, %rcx          // j = 0
.L3_inner:
    cmpq %rbx, %rcx
    jge .L3_inner_done

    movsd (%r15,%rcx,8), %xmm0
    mulsd (%r13,%rcx,8), %xmm0
    addsd %xmm0, %xmm4
    incq %rcx
    jmp .L3_inner
.L3_inner_done:
    movsd -32(%rbp), %xmm0   // alpha
    mulsd %xmm4, %xmm0
    movsd (%r10,%r8,8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r10,%r8,8)

    incq %r8
    jmp .L3_outer
.L3_done:

    // epilogue
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size gemver, .-gemver
