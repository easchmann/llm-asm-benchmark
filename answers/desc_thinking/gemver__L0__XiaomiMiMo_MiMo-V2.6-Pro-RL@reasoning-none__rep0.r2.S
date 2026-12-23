/**
 * void gemver(long n, double alpha, double beta, double *A, const double *u1,
 *             const double *v1, const double *u2, const double *v2,
 *             double *w, double *x, const double *y, const double *z);
 *
 * System V AMD64 ABI:
 * rdi: n
 * xmm0: alpha
 * xmm1: beta
 * rsi: A
 * rdx: u1
 * rcx: v1
 * r8:  u2
 * r9:  v2
 * [rsp+8]: w
 * [rsp+16]: x
 * [rsp+24]: y
 * [rsp+32]: z
 */

    .text
    .globl gemver
    .type gemver, @function

gemver:
    # --------------------------------------------------------------------
    # Prologue: Save callee-saved registers
    # --------------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # --------------------------------------------------------------------
    # Load stack arguments
    # We pushed 6 registers (48 bytes).
    # Argument 'w' is at [origin_rsp + 8]. After pushes, [current_rsp + 56].
    # Argument 'x' is at [current_rsp + 64].
    # Argument 'y' is at [current_rsp + 72].
    # Argument 'z' is at [current_rsp + 80].
    # --------------------------------------------------------------------
    movq    56(%rsp), %rbx   # Load w
    movq    64(%rsp), %rbp   # Load x
    movq    72(%rsp), %r12   # Load y
    movq    80(%rsp), %r13   # Load z

    # --------------------------------------------------------------------
    # Setup alpha and beta
    # --------------------------------------------------------------------
    movapd  %xmm0, %xmm8     # alpha
    movapd  %xmm1, %xmm9     # beta

    vbroadcastsd %xmm8, %ymm8    # ymm8 = [alpha, alpha, alpha, alpha]
    vbroadcastsd %xmm9, %ymm9    # ymm9 = [beta,  beta,  beta,  beta ]
    vbroadcastsd %xmm8, %ymm15   # ymm15 = [alpha, alpha, alpha, alpha] (for w)
    vbroadcastsd %xmm9, %ymm14   # ymm14 = [beta,  beta,  beta,  beta ]

    # --------------------------------------------------------------------
    # Loop 1: A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # --------------------------------------------------------------------
    xorq    %r10, %r10       # i = 0
.Lloop1_rows:
    cmpq    %rdi, %r10
    jge     .Lloop1_done

    # Compute row pointer for A
    movq    %r10, %rax
    imulq   %rdi, %rax
    leaq    (%rsi, %rax, 8), %r11

    # Broadcast u1[i] and u2[i]
    vbroadcastsd (%rdx, %r10, 8), %ymm2
    vbroadcastsd (%r8,  %r10, 8), %ymm3

    # Vectorized Inner Loop (4 doubles per iter)
    xorq    %r15, %r15       # j = 0
    movq    %rdi, %r14
    shrq    $2, %r14         # n / 4
    testq   %r14, %r14
    jz      .Lloop1_scalar

.Lloop1_vec:
    vmovupd (%rcx, %r15, 8), %ymm4
    vmovupd (%r9,  %r15, 8), %ymm5
    
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    vaddpd  (%r11, %r15, 8), %ymm4, %ymm6
    vmovupd %ymm6, (%r11, %r15, 8)

    addq    $4, %r15
    cmpq    %r15, %r14
    jg      .Lloop1_vec

.Lloop1_scalar:
    cmpq    %rdi, %r15
    jge     .Lloop1_next_row

.Lloop1_scalar_lp:
    vmovsd  (%rcx, %r15, 8), %xmm4
    vmovsd  (%r9,  %r15, 8), %xmm5
    
    # Use xmm2[0] and xmm3[0] which hold u1[i] and u2[i]
    vmulsd  %xmm2, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm5, %xmm5
    
    vaddsd  (%r11, %r15, 8), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm6
    vmovsd  %xmm6, (%r11, %r15, 8)

    incq    %r15
    cmpq    %rdi, %r15
    jl      .Lloop1_scalar_lp

.Lloop1_next_row:
    incq    %r10
    jmp     .Lloop1_rows

.Lloop1_done:

    # --------------------------------------------------------------------
    # Loop 2: x[i] += beta * A[j*n + i] * y[j]
    # --------------------------------------------------------------------
    xorq    %r10, %r10       # i = 0

.Lloop2_scalar_i:
    cmpq    %rdi, %r10
    jge     .Lloop2_done

    # Load x[i]
    vmovsd  (%rbp, %r10, 8), %xmm12

    xorq    %rax, %rax
    vpxor   %xmm4, %xmm4, %xmm4

.Lloop2_scalar_j:
    cmpq    %rdi, %rax
    jge     .Lloop2_scalar_i_update

    vmovsd  (%r12, %rax, 8), %xmm5

    movq    %rax, %r11
    imulq   %rdi, %r11
    addq    %r10, %r11
    vmovsd  (%rsi, %r11, 8), %xmm6

    vmulsd  %xmm6, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4

    incq    %rax
    jmp     .Lloop2_scalar_j

.Lloop2_scalar_i_update:
    vmulsd  %xmm9, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm12, %xmm12
    vmovsd  %xmm12, (%rbp, %r10, 8)

    incq    %r10
    jmp     .Lloop2_scalar_i

.Lloop2_done:

    # --------------------------------------------------------------------
    # Loop 3: x[i] += z[i]
    # --------------------------------------------------------------------
    xorq    %r10, %r10

.Lloop3_scalar:
    cmpq    %rdi, %r10
    jge     .Lloop3_done

    vmovsd  (%rbp, %r10, 8), %xmm0
    vmovsd  (%r13, %r10, 8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp, %r10, 8)

    incq    %r10
    jmp     .Lloop3_scalar

.Lloop3_done:

    # --------------------------------------------------------------------
    # Loop 4: w[i] += alpha * A[i*n + j] * x[j]
    # --------------------------------------------------------------------
    xorq    %r10, %r10

.Lloop4_rows:
    cmpq    %rdi, %r10
    jge     .Ldone

    movq    %r10, %rax
    imulq   %rdi, %rax
    leaq    (%rsi, %rax, 8), %r11

    xorq    %r15, %r15
    movq    %rdi, %r14
    andq    $-4, %r14
    
    vpxor   %ymm4, %ymm4, %ymm4

.Lloop4_vec:
    cmpq    %r14, %r15
    jge     .Lloop4_reduce_vec

    vmovupd (%r11, %r15, 8), %ymm0
    vmovupd (%rbp, %r15, 8), %ymm1

    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4

    addq    $4, %r15
    jmp     .Lloop4_vec

.Lloop4_reduce_vec:
    # Horizontal sum of ymm4
    vextractf128 $1, %ymm4, %xmm0
    vaddpd  %xmm0, %xmm4, %xmm0       # Sum of low and high 128-bit halves
    vshufpd $1, %xmm0, %xmm0, %xmm5   # Swap the two doubles in xmm0
    vaddsd  %xmm0, %xmm5, %xmm7       # Scalar sum = A+B

    # Scalar Cleanup
    cmpq    %rdi, %r15
    jge     .Lloop4_store

.Lloop4_scalar:
    vmovsd  (%r11, %r15, 8), %xmm0
    vmovsd  (%rbp, %r15, 8), %xmm1
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm7, %xmm7
    incq    %r15
    cmpq    %rdi, %r15
    jl      .Lloop4_scalar

.Lloop4_store:
    # w[i] += alpha * sum
    vmovsd  (%rbx, %r10, 8), %xmm1
    vmulsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx, %r10, 8)

    incq    %r10
    jmp     .Lloop4_rows

.Ldone:
    # --------------------------------------------------------------------
    # Epilogue
    # --------------------------------------------------------------------
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
