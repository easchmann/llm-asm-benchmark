.text
.globl mm3
.type mm3, @function

// Zero matrix macro
// Uses r12=rows, r13=cols, rdi=ptr (clobbers r8-r11, xmm0/ymm0)
.macro ZERO_MAT
    movq %r12, %r8          // i = rows
    vxorps %ymm0, %ymm0, %ymm0
.Lzero_i\@:
    testq %r8, %r8
    je .Lzero_end\@
    decq %r8
    movq %r13, %r9          // j = cols
    movq %rdi, %r10         // row pointer
.Lzero_j\@:
    testq %r9, %r9
    je .Lzero_next\@
    cmpq $4, %r9
    jb .Lzero_scalar\@
    vmovupd %ymm0, (%r10)
    addq $32, %r10
    subq $4, %r9
    jmp .Lzero_j\@
.Lzero_scalar\@:
    vmovsd %xmm0, (%r10)
    addq $8, %r10
    decq %r9
    jmp .Lzero_j\@
.Lzero_next\@:
    leaq (%rdi, %r13, 8), %rdi
    jmp .Lzero_i\@
.Lzero_end\@:
.endm

// Matrix multiply accumulate: Z += X*Y
// Uses r12=rows, r13=inner, r14=cols, rsi=X, rdx=Y, rdi=Z
// Clobbers rax, rbx, rcx, r8-r11, xmm0/ymm0-3
.macro MULTIPLY
    movq %r12, %r8          // i = rows
.Lmult_i\@:
    testq %r8, %r8
    je .Lmult_done\@
    decq %r8
    // x_ptr = X + i*inner
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%rsi, %rax, 8), %r11
    // z_base = Z + i*cols
    movq %r8, %rax
    imulq %r14, %rax
    leaq (%rdi, %rax, 8), %r10
    // k loop
    movq %r13, %r9          // k = inner
.Lmult_k\@:
    testq %r9, %r9
    je .Lmult_next_i\@
    decq %r9
    vmovsd (%r11), %xmm0
    vbroadcastsd %xmm0, %ymm1
    // y_row = Y + k*cols
    movq %r9, %rax
    imulq %r14, %rax
    leaq (%rdx, %rax, 8), %rax
    // z_ptr = z_base
    movq %r10, %rbx
    // j loop
    movq %r14, %rcx         // j = cols
.Lmult_j\@:
    testq %rcx, %rcx
    je .Lmult_k_done\@
    cmpq $4, %rcx
    jb .Lmult_scalar\@
    // vector 4 doubles
    vmovupd (%rax), %ymm2
    vmovupd (%rbx), %ymm3
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx)
    addq $32, %rax
    addq $32, %rbx
    subq $4, %rcx
    jmp .Lmult_j\@
.Lmult_scalar\@:
    vmovsd (%rax), %xmm2
    vmovsd (%rbx), %xmm3
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rbx)
    addq $8, %rax
    addq $8, %rbx
    decq %rcx
    jmp .Lmult_j\@
.Lmult_k_done\@:
    addq $8, %r11           // advance x_ptr to next k
    jmp .Lmult_k\@
.Lmult_next_i\@:
    jmp .Lmult_i\@
.Lmult_done\@:
.endm

mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $112, %rsp

    // Save arguments to stack locals
    movq %rdi, -72(%rbp)    // ni
    movq %rsi, -80(%rbp)    // nj
    movq %rdx, -88(%rbp)    // nk
    movq %rcx, -96(%rbp)    // nl
    movq %r8, -64(%rbp)     // nm
    movq %r9, -40(%rbp)     // E
    movq 16(%rbp), %rax
    movq %rax, -8(%rbp)     // A
    movq 24(%rbp), %rax
    movq %rax, -16(%rbp)    // B
    movq 32(%rbp), %rax
    movq %rax, -48(%rbp)    // F
    movq 40(%rbp), %rax
    movq %rax, -24(%rbp)    // C
    movq 48(%rbp), %rax
    movq %rax, -32(%rbp)    // D
    movq 56(%rbp), %rax
    movq %rax, -56(%rbp)    // G

    // Zero E (ni x nj)
    movq -72(%rbp), %r12    // ni
    movq -80(%rbp), %r13    // nj
    movq -40(%rbp), %rdi    // E
    ZERO_MAT

    // Zero F (nj x nl)
    movq -80(%rbp), %r12    // nj
    movq -96(%rbp), %r13    // nl
    movq -48(%rbp), %rdi    // F
    ZERO_MAT

    // Zero G (ni x nl)
    movq -72(%rbp), %r12    // ni
    movq -96(%rbp), %r13    // nl
    movq -56(%rbp), %rdi    // G
    ZERO_MAT

    // E = A * B
    movq -72(%rbp), %r12    // rows = ni
    movq -88(%rbp), %r13    // inner = nk
    movq -80(%rbp), %r14    // cols = nj
    movq -8(%rbp), %rsi     // A
    movq -16(%rbp), %rdx    // B
    movq -40(%rbp), %rdi    // E
    MULTIPLY

    // F = C * D
    movq -80(%rbp), %r12    // rows = nj
    movq -64(%rbp), %r13    // inner = nm
    movq -96(%rbp), %r14    // cols = nl
    movq -24(%rbp), %rsi    // C
    movq -32(%rbp), %rdx    // D
    movq -48(%rbp), %rdi    // F
    MULTIPLY

    // G = E * F
    movq -72(%rbp), %r12    // rows = ni
    movq -80(%rbp), %r13    // inner = nj
    movq -96(%rbp), %r14    // cols = nl
    movq -40(%rbp), %rsi    // E
    movq -48(%rbp), %rdx    // F
    movq -56(%rbp), %rdi    // G
    MULTIPLY

    // Epilogue
    addq $112, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm3, .-mm3
