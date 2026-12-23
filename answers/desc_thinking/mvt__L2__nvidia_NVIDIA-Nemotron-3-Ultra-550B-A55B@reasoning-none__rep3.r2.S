/*
 * mvt: x1 = x1 + A * y_1; x2 = x2 + A^T * y_2
 * x86-64, System V AMD64 ABI, AVX2
 */
.text
.balign 32
.globl mvt
.type mvt, @function
mvt:
    /* Registers (System V AMD64 ABI):
     *   RDI = n
     *   RSI = x1
     *   RDX = x2
     *   RCX = y_1
     *   R8  = y_2
     *   R9  = A
     */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp          /* rbp = n */
    movq    %rsi, %r14          /* r14 = x1 */
    movq    %rdx, %r15          /* r15 = x2 */
    movq    %rcx, %r12          /* r12 = y_1 */
    movq    %r8,  %r13          /* r13 = y_2 */
    movq    %r9,  %rbx          /* rbx = A */

    testq   %rbp, %rbp
    jle     .Lexit

    /* Loop over i = 0 .. n-1 */
    xorq    %rax, %rax          /* i = 0 */
    .balign 16
.Louter:
    /* x1[i] += sum_j A[i][j] * y_1[j]  (vectorized) */
    vxorpd  %ymm0, %ymm0, %ymm0         /* sum vector */
    xorq    %rcx, %rcx                  /* j = 0 */
    imulq   %rbp, %rax, %rdx            /* rdx = i * n */

    .balign 16
.Lx1_vec:
    cmpq    %rbp, %rcx
    jae     .Lx1_scalar
    vmovupd (%rbx,%rdx,8), %ymm1        /* A[i][j..j+3] */
    vmovupd (%r12,%rcx,8), %ymm2        /* y_1[j..j+3] */
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rcx
    addq    $4, %rdx
    jmp     .Lx1_vec

.Lx1_scalar:
    /* Remainder loop for x1 */
    cmpq    %rbp, %rcx
    jae     .Lx1_hsum
    vmovsd  (%rbx,%rdx,8), %xmm1
    vmovsd  (%r12,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    incq    %rdx
    jmp     .Lx1_scalar

.Lx1_hsum:
    /* Horizontal add of %ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  (%r14,%rax,8), %xmm0, %xmm0 /* x1[i] += sum */
    vmovsd  %xmm0, (%r14,%rax,8)

    /* x2[i] += sum_j A[j][i] * y_2[j]  (scalar, strided access) */
    vxorpd  %xmm0, %xmm0, %xmm0         /* sum scalar */
    xorq    %rcx, %rcx                  /* j = 0 */
    movq    %rax, %rdx                  /* rdx = i (column index) */

    .balign 16
.Lx2_loop:
    cmpq    %rbp, %rcx
    jae     .Lx2_done
    /* A[j][i] = A[j*n + i] = A[rdx + rbx] where rdx = j*n */
    movq    %rbx, %rsi
    addq    %rdx, %rsi
    vmovsd  (%rsi), %xmm1               /* A[j][i] */
    vmovsd  (%r13,%rcx,8), %xmm2        /* y_2[j] */
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    addq    %rbp, %rdx                  /* next row: rdx += n */
    jmp     .Lx2_loop

.Lx2_done:
    vaddsd  (%r15,%rax,8), %xmm0, %xmm0 /* x2[i] += sum */
    vmovsd  %xmm0, (%r15,%rax,8)

    /* Next i */
    incq    %rax
    cmpq    %rbp, %rax
    jl      .Louter

.Lexit:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mvt, .-mvt
