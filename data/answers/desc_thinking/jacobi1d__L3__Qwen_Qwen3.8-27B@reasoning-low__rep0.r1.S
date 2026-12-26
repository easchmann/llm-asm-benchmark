    .text
    .globl jacobi1d
    .type  jacobi1d, @function

jacobi1d:
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r8
    push   %r9
    push   %r10

    // Save arguments to callee-saved / temp registers
    mov    %rdi, %r12      // r12 = tsteps
    mov    %rsi, %r13      // r13 = n
    mov    %rdx, %r14      // r14 = A
    mov    %rcx, %r15      // r15 = B

    // Preload 1.0/3.0 into ymm6 (all four lanes) and xmm6 (scalar)
    movsd  .Lone_third(%rip), %xmm6
    vbroadcastsd %xmm6, %ymm6

    // Compute interior element count and split into vector + scalar parts
    mov    %r13, %r8
    sub    $2, %r8            // r8 = n - 2
    mov    %r8, %r9
    shr    $2, %r9            // r9  = (n-2) / 4  (AVX blocks of 4)
    mov    %r8, %r10
    and    $3, %r10           // r10 = (n-2) % 4  (scalar tail)

.Ltstep:
    // ── Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3,  i = 1..n-2 ──
    lea    8(%r14), %rax      // rax = &A[1]
    lea    8(%r15), %rbx      // rbx = &B[1]
    mov    %r9, %rcx

.Lvec_p1:
    vmovupd -8(%rax), %ymm1   // [A[i-1], A[i], A[i+1], A[i+2]]
    vmovupd  (%rax), %ymm2    // [A[i],   A[i+1], A[i+2], A[i+3]]
    vmovupd  8(%rax), %ymm3   // [A[i+1], A[i+2], A[i+3], A[i+4]]
    vaddpd   %ymm2, %ymm1, %ymm1
    vaddpd   %ymm3, %ymm1, %ymm1
    vmulpd   %ymm6, %ymm1, %ymm1
    vmovupd  %ymm1, (%rbx)
    add    $32, %rax
    add    $32, %rbx
    dec    %rcx
    jnz    .Lvec_p1

    // Scalar tail for pass 1
    mov    %r10, %rcx
.Lsca_p1:
    jz     .Lend_s1
    movsd  -8(%rax), %xmm1
    movsd  (%rax),   %xmm2
    movsd  8(%rax),  %xmm3
    addsd  %xmm2, %xmm1
    addsd  %xmm3, %xmm1
    mulsd  %xmm6, %xmm1
    movsd  %xmm1, (%rbx)
    add    $8, %rax
    add    $8, %rbx
    dec    %rcx
    jmp    .Lsca_p1
.Lend_s1:

    // ── Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3,  i = 1..n-2 ──
    lea    8(%r15), %rax      // rax = &B[1]
    lea    8(%r14), %rbx      // rbx = &A[1]
    mov    %r9, %rcx

.Lvec_p2:
    vmovupd -8(%rax), %ymm1
    vmovupd  (%rax), %ymm2
    vmovupd  8(%rax), %ymm3
    vaddpd   %ymm2, %ymm1, %ymm1
    vaddpd   %ymm3, %ymm1, %ymm1
    vmulpd   %ymm6, %ymm1, %ymm1
    vmovupd  %ymm1, (%rbx)
    add    $32, %rax
    add    $32, %rbx
    dec    %rcx
    jnz    .Lvec_p2

    // Scalar tail for pass 2
    mov    %r10, %rcx
.Lsca_p2:
    jz     .Lend_s2
    movsd  -8(%rax), %xmm1
    movsd  (%rax),   %xmm2
    movsd  8(%rax),  %xmm3
    addsd  %xmm2, %xmm1
    addsd  %xmm3, %xmm1
    mulsd  %xmm6, %xmm1
    movsd  %xmm1, (%rbx)
    add    $8, %rax
    add    $8, %rbx
    dec    %rcx
    jmp    .Lsca_p2
.Lend_s2:

    dec    %r12
    jnz    .Ltstep

    pop    %r10
    pop    %r9
    pop    %r8
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lone_third:
    .quad  0x3F55555555555555   // IEEE 754 double: 1.0/3.0
