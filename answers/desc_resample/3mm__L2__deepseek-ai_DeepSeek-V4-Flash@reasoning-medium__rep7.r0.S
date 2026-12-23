    .text
    .globl mm3
    .type mm3, @function

mm3:
    // Prologue: save callee-saved registers and set up frame
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $96, %rsp        // allocate local scratch area

    // Store all arguments into local memory
    movq %rdi, -64(%rbp)   // ni
    movq %rsi, -72(%rbp)   // nj
    movq %rdx, -80(%rbp)   // nk
    movq %rcx, -88(%rbp)   // nl
    movq %r8,  -96(%rbp)   // nm
    movq %r9,  -8(%rbp)    // E
    movq 16(%rbp), %rax
    movq %rax, -16(%rbp)   // A
    movq 24(%rbp), %rax
    movq %rax, -24(%rbp)   // B
    movq 32(%rbp), %rax
    movq %rax, -32(%rbp)   // F
    movq 40(%rbp), %rax
    movq %rax, -40(%rbp)   // C
    movq 48(%rbp), %rax
    movq %rax, -48(%rbp)   // D
    movq 56(%rbp), %rax
    movq %rax, -56(%rbp)   // G

    // Macro for scalar matrix multiplication: C = A * B
    // Expects:
    //   rcx = rows, rsi = inner, rdx = cols,
    //   rdi = A, r8 = B, r9 = C
    // Clobbers rax, rbx, r10, r11, r12, xmm0, xmm1, xmm2
    .macro MMUL_SCALAR
        xorq %r10, %r10
    .Lmm_i_\@:
        xorq %r11, %r11
    .Lmm_j_\@:
        xorpd %xmm0, %xmm0
        xorq %r12, %r12
        movq %r10, %rax
        imulq %rsi, %rax       // i * inner
    .Lmm_k_\@:
        movq %r12, %rbx
        addq %rax, %rbx
        movsd (%rdi,%rbx,8), %xmm1
        movq %r12, %rbx
        imulq %rdx, %rbx
        addq %r11, %rbx
        movsd (%r8,%rbx,8), %xmm2
        mulsd %xmm1, %xmm2
        addsd %xmm2, %xmm0
        incq %r12
        cmpq %rsi, %r12
        jne .Lmm_k_\@
        // store C[i][j]
        movq %r10, %rbx
        imulq %rdx, %rbx      // i * cols
        addq %r11, %rbx
        movsd %xmm0, (%r9,%rbx,8)
        incq %r11
        cmpq %rdx, %r11
        jne .Lmm_j_\@
        incq %r10
        cmpq %rcx, %r10
        jne .Lmm_i_\@
    .endm

    // Step 1: E = A * B   (E: ni x nj)
    movq -64(%rbp), %rcx    // ni
    movq -80(%rbp), %rsi    // nk
    movq -72(%rbp), %rdx    // nj
    movq -16(%rbp), %rdi    // A
    movq -24(%rbp), %r8     // B
    movq -8(%rbp),  %r9     // E
    MMUL_SCALAR

    // Step 2: F = C * D   (F: nj x nl)
    movq -72(%rbp), %rcx    // nj
    movq -96(%rbp), %rsi    // nm
    movq -88(%rbp), %rdx    // nl
    movq -40(%rbp), %rdi    // C
    movq -48(%rbp), %r8     // D
    movq -32(%rbp), %r9     // F
    MMUL_SCALAR

    // Step 3: G = E * F   (G: ni x nl)
    movq -64(%rbp), %rcx    // ni
    movq -72(%rbp), %rsi    // nj
    movq -88(%rbp), %rdx    // nl
    movq -8(%rbp),  %rdi    // E
    movq -32(%rbp), %r8     // F
    movq -56(%rbp), %r9     // G
    MMUL_SCALAR

    // Epilogue: restore stack and callee-saved registers
    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    retq
.size mm3, .-mm3
