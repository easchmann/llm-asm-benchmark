.globl syrk
.type syrk, @function

syrk:
    // Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Reserve space for alpha and beta
    subq    $16, %rsp
    movsd   %xmm0, (%rsp)      // alpha
    movsd   %xmm1, 8(%rsp)     // beta

    // Load arguments according to System V:
    //   n   -> %rdi
    //   m   -> %rsi
    //   C   -> %rcx
    //   A   -> %r8
    movq    %rdi, %r15         // n
    movq    %rsi, %r14         // m
    movq    %rcx, %r13         // use r13 for C (callee-saved)
    movq    %r8,  %r9          // use r9 for A (caller-saved, safe)

    // We will use r8 for C in address computations; copy from r13
    movq    %r13, %r8          // %r8 = C

    xorl    %ebx, %ebx         // i = 0

.Lloop_i:
    cmpq    %r15, %rbx
    jge     .Lend

    xorl    %r12d, %r12d       // j = 0

.Lloop_j:
    cmpq    %rbx, %r12
    jg      .Lnext_i

    // r10 = A + i*m
    movq    %rbx, %rax
    imulq   %r14, %rax
    movq    %r9, %r10
    addq    %rax, %r10

    // r11 = A + j*m
    movq    %r12, %rax
    imulq   %r14, %rax
    movq    %r9, %r11
    addq    %rax, %r11

    // Accumulator = 0
    vxorpd  %ymm0, %ymm0, %ymm0

    // Vectorized loop over k (chunks of 4)
    movq    %r14, %rcx
    shrq    $2, %rcx            // rcx = m / 4
    testq   %rcx, %rcx
    jz      .Lno_vec

.Lvec_loop:
    vmovupd (%r10), %ymm1
    vmovupd (%r11), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm0
    addq    $32, %r10
    addq    $32, %r11
    decq    %rcx
    jnz     .Lvec_loop

.Lno_vec:
    // Reduce 256-bit accumulator to 64-bit scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    // Scalar remainder (m % 4)
    movq    %r14, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lupdate

.Lrem_loop:
    movsd   (%r10), %xmm4
    movsd   (%r11), %xmm5
    mulsd   %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    addq    $8, %r10
    addq    $8, %r11
    decq    %rcx
    jnz     .Lrem_loop

.Lupdate:
    // Compute &C[i][j]
    movq    %rbx, %rax
    imulq   %r15, %rax
    addq    %r12, %rax
    leaq    (%r8,%rax,8), %rdx

    // Load C[i][j]
    movsd   (%rdx), %xmm4

    // alpha * sum
    movsd   (%rsp), %xmm5
    mulsd   %xmm5, %xmm0

    // beta * C[i][j]
    movsd   8(%rsp), %xmm5
    mulsd   %xmm5, %xmm4

    // alpha*sum + beta*C[i][j]
    vaddsd  %xmm4, %xmm0, %xmm0
    movsd   %xmm0, (%rdx)

    incq    %r12
    jmp     .Lloop_j

.Lnext_i:
    incq    %rbx
    jmp     .Lloop_i

.Lend:
    // Epilogue
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size syrk, .-syrk
