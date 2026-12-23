    .text
    .globl jacobi1d
    .type  jacobi1d, @function

jacobi1d:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* r12 = base A */
    movq    %rdx, %r12
    /* r13 = base B */
    movq    %rcx, %r13
    /* r14 = n - 2 (number of interior elements) */
    movq    %rsi, %r14
    subq    $2, %r14

    /* If tsteps <= 0, just return (spec says >=1, but be safe) */
    cmpq    $0, %rdi
    jle     .Ldone

    /* Preload the constant 0.5 into a YMM register.
     * 0.5 = 0x3FE0000000000000 */
    movabs  $0x3FE0000000000000, %rax
    movq    %rax, %xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   /* ymm0 = {0.5, 0.5, 0.5, 0.5} */

.Louter:
    /* ---------- Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) * 0.5 ---------- */
    /* src = A, dst = B */
    leaq    8(%r12), %r8       /* r8 = &A[1] */
    leaq    8(%r13), %r9       /* r9 = &B[1] */
    movq    %r14, %rsi         /* rsi = count of interior elements */

.Lvec_b:
    cmpq    $4, %rsi
    jl      .Lscal_b
.Lvec_b_body:
    /* For 4 consecutive interior elements starting at r8:
     * We need:
     * vL: A[i-1], A[i], A[i+1], A[i+2]  -> load from r8 - 8
     * vM: A[i], A[i+1], A[i+2], A[i+3]  -> load from r8
     * vR: A[i+1], A[i+2], A[i+3], A[i+4] -> load from r8 + 8
     * Result: (vL + vM + vR) * 0.5
     */
    vmovupd -8(%r8),  %ymm1
    vmovupd (%r8),    %ymm2
    vmovupd 8(%r8),   %ymm3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9)
    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %rsi
    cmpq    $4, %rsi
    jge     .Lvec_b_body

.Lscal_b:
    /* Scalar remainder for B from A */
.Lscal_b_loop:
    cmpq    $0, %rsi
    je      .Lvec_a
    /* For single element at index i (r8 points to A[i]):
     * B[i] = (A[i-1] + A[i] + A[i+1]) * 0.5
     */
    movsd   -8(%r8), %xmm1
    movsd   (%r8),   %xmm2
    movsd   8(%r8),  %xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rsi
    jmp     .Lscal_b_loop

.Lvec_a:
    /* ---------- Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) * 0.5 ---------- */
    /* src = B, dst = A */
    leaq    8(%r13), %r8       /* r8 = &B[1] */
    leaq    8(%r12), %r9       /* r9 = &A[1] */
    movq    %r14, %rsi

.Lvec_a_loop:
    cmpq    $4, %rsi
    jl      .Lscal_a
.Lvec_a_body:
    vmovupd -8(%r8),  %ymm1
    vmovupd (%r8),    %ymm2
    vmovupd 8(%r8),   %ymm3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9)
    addq    $32, %r8
    addq    $32, %r9
    subq    $4, %rsi
    cmpq    $4, %rsi
    jge     .Lvec_a_body

.Lscal_a:
.Lscal_a_loop:
    cmpq    $0, %rsi
    je      .Louter_next
    movsd   -8(%r8), %xmm1
    movsd   (%r8),   %xmm2
    movsd   8(%r8),  %xmm3
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rsi
    jmp     .Lscal_a_loop

.Louter_next:
    /* Decrement outer loop counter */
    decq    %rdi
    jg      .Louter

.Ldone:
    /* Restore callee-saved registers */
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size jacobi1d, .-jacobi1d
    .section .note.GNU-stack,"",@progbits
