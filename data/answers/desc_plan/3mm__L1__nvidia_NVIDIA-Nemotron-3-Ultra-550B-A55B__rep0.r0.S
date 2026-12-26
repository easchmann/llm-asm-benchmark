/* mm3.S - AVX2 implementation of triple matrix multiplication */
#include <asm/asm.h>

    .section .text
    .p2align 4
    .globl mm3
    .type mm3, @function
mm3:
    /* Prologue: save callee-saved registers and align stack */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # 6*8=48 + 8 = 56, 16-byte aligned

    /* Save 6th argument (E) in padding slot */
    movq    %r9, (%rsp)         # base_E

    /* Move size arguments to callee-saved registers */
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl
    movq    %r8, %rbx           # nm

    /* Load matrix pointers from stack (relative to rsp after prologue) */
    /* Stack layout: [rsp]=E, [rsp+8]=A, [rsp+16]=B, [rsp+24]=F, [rsp+32]=C, [rsp+40]=D, [rsp+48]=G */
    /* Also saved registers: rbx@rsp+56, rbp@rsp+64, r12@rsp+72, r13@rsp+80, r14@rsp+88, r15@rsp+96 */

    /* ============================================================
     * First multiplication: E = A * B
     * A: ni x nk, B: nk x nj, E: ni x nj
     * ============================================================ */
    movq    56(%rsp), %r8       # base_A
    movq    64(%rsp), %r9       # base_B
    movq    (%rsp),  %r10       # base_E

    /* Strides in bytes */
    movq    %r14, %r11          # nk
    salq    $3, %r11            # stride_A = nk * 8
    movq    %r13, %rcx          # nj
    salq    $3, %rcx            # stride_B = stride_E = nj * 8

    /* i loop */
    xorq    %rdi, %rdi          # i = 0
    movq    %r8, %rax           # current A row = base_A
    movq    %r10, %rdx          # current E row = base_E
.L_i1:
    /* Zero E[i][*] */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rsi, %rsi          # j_vec = 0
.L_zero_E_vec:
    vmovupd %ymm0, (%rdx, %rsi, 1)
    addq    $32, %rsi
    cmpq    %rcx, %rsi
    jne     .L_zero_E_vec
    /* Scalar zero remainder */
    xorq    %rsi, %rsi
.L_zero_E_sca:
    vmovsd  %xmm0, (%rdx, %rsi, 8)
    incq    %rsi
    cmpq    %r13, %rsi
    jne     .L_zero_E_sca

    /* k loop */
    xorq    %rsi, %rsi          # k = 0
    movq    %r9, %rbp           # current B row = base_B
.L_k1:
    /* Broadcast A[i,k] */
    leaq    (%rax, %rsi, 8), %r8
    vbroadcastsd (%r8), %ymm0

    /* Vectorized j loop */
    movq    %rbp, %r9           # B row pointer
    movq    %rdx, %r10          # E row pointer
    xorq    %r8, %r8            # j_vec = 0
.L_j1_vec:
    vmovupd (%r9, %r8, 1), %ymm1
    vmovupd (%r10, %r8, 1), %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r10, %r8, 1)
    addq    $32, %r8
    cmpq    %rcx, %r8
    jne     .L_j1_vec

    /* Scalar remainder j loop */
    movq    %r8, %rsi
    shrq    $3, %rsi            # j = j_vec / 8
.L_j1_sca:
    vmovsd  (%r9, %rsi, 8), %xmm1
    vmovsd  (%r10, %rsi, 8), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10, %rsi, 8)
    incq    %rsi
    cmpq    %r13, %rsi
    jne     .L_j1_sca

    /* Next k */
    addq    %rcx, %rbp          # advance B row by stride_B
    incq    %rsi
    cmpq    %r14, %rsi
    jne     .L_k1

    /* Next i */
    addq    %r11, %rax          # advance A row by stride_A
    addq    %rcx, %rdx          # advance E row by stride_E
    incq    %rdi
    cmpq    %r12, %rdi
    jne     .L_i1


    /* ============================================================
     * Second multiplication: F = C * D
     * C: nj x nm, D: nm x nl, F: nj x nl
     * ============================================================ */
    movq    88(%rsp), %r8       # base_C
    movq    96(%rsp), %r9       # base_D
    movq    80(%rsp), %r10      # base_F

    /* Strides */
    movq    %rbx, %r11          # nm
    salq    $3, %r11            # stride_C = nm * 8
    movq    %r15, %rcx          # nl
    salq    $3, %rcx            # stride_D = stride_F = nl * 8

    /* i loop (rows of C/F) */
    xorq    %rdi, %rdi          # i = 0
    movq    %r8, %rax           # current C row
    movq    %r10, %rdx          # current F row
.L_i2:
    /* Zero F[i][*] */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rsi, %rsi
.L_zero_F_vec:
    vmovupd %ymm0, (%rdx, %rsi, 1)
    addq    $32, %rsi
    cmpq    %rcx, %rsi
    jne     .L_zero_F_vec
    xorq    %rsi, %rsi
.L_zero_F_sca:
    vmovsd  %xmm0, (%rdx, %rsi, 8)
    incq    %rsi
    cmpq    %r15, %rsi
    jne     .L_zero_F_sca

    /* k loop */
    xorq    %rsi, %rsi          # k = 0
    movq    %r9, %rbp           # current D row
.L_k2:
    /* Broadcast C[i,k] */
    leaq    (%rax, %rsi, 8), %r8
    vbroadcastsd (%r8), %ymm0

    /* Vectorized j loop */
    movq    %rbp, %r9
    movq    %rdx, %r10
    xorq    %r8, %r8
.L_j2_vec:
    vmovupd (%r9, %r8, 1), %ymm1
    vmovupd (%r10, %r8, 1), %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r10, %r8, 1)
    addq    $32, %r8
    cmpq    %rcx, %r8
    jne     .L_j2_vec

    /* Scalar remainder */
    movq    %r8, %rsi
    shrq    $3, %rsi
.L_j2_sca:
    vmovsd  (%r9, %rsi, 8), %xmm1
    vmovsd  (%r10, %rsi, 8), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10, %rsi, 8)
    incq    %rsi
    cmpq    %r15, %rsi
    jne     .L_j2_sca

    /* Next k */
    addq    %rcx, %rbp
    incq    %rsi
    cmpq    %rbx, %rsi
    jne     .L_k2

    /* Next i */
    addq    %r11, %rax
    addq    %rcx, %rdx
    incq    %rdi
    cmpq    %r13, %rdi
    jne     .L_i2


    /* ============================================================
     * Third multiplication: G = E * F
     * E: ni x nj, F: nj x nl, G: ni x nl
     * ============================================================ */
    movq    (%rsp),   %r8       # base_E
    movq    80(%rsp), %r9       # base_F
    movq    104(%rsp), %r10     # base_G

    /* Strides */
    movq    %r13, %r11          # nj
    salq    $3, %r11            # stride_E = nj * 8
    movq    %r15, %rcx          # nl
    salq    $3, %rcx            # stride_F = stride_G = nl * 8

    /* i loop */
    xorq    %rdi, %rdi          # i = 0
    movq    %r8, %rax           # current E row
    movq    %r10, %rdx          # current G row
.L_i3:
    /* Zero G[i][*] */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rsi, %rsi
.L_zero_G_vec:
    vmovupd %ymm0, (%rdx, %rsi, 1)
    addq    $32, %rsi
    cmpq    %rcx, %rsi
    jne     .L_zero_G_vec
    xorq    %rsi, %rsi
.L_zero_G_sca:
    vmovsd  %xmm0, (%rdx, %rsi, 8)
    incq    %rsi
    cmpq    %r15, %rsi
    jne     .L_zero_G_sca

    /* k loop */
    xorq    %rsi, %rsi          # k = 0
    movq    %r9, %rbp           # current F row
.L_k3:
    /* Broadcast E[i,k] */
    leaq    (%rax, %rsi, 8), %r8
    vbroadcastsd (%r8), %ymm0

    /* Vectorized j loop */
    movq    %rbp, %r9
    movq    %rdx, %r10
    xorq    %r8, %r8
.L_j3_vec:
    vmovupd (%r9, %r8, 1), %ymm1
    vmovupd (%r10, %r8, 1), %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%r10, %r8, 1)
    addq    $32, %r8
    cmpq    %rcx, %r8
    jne     .L_j3_vec

    /* Scalar remainder */
    movq    %r8, %rsi
    shrq    $3, %rsi
.L_j3_sca:
    vmovsd  (%r9, %rsi, 8), %xmm1
    vmovsd  (%r10, %rsi, 8), %xmm2
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10, %rsi, 8)
    incq    %rsi
    cmpq    %r15, %rsi
    jne     .L_j3_sca

    /* Next k */
    addq    %rcx, %rbp
    incq    %rsi
    cmpq    %r13, %rsi
    jne     .L_k3

    /* Next i */
    addq    %r11, %rax
    addq    %rcx, %rdx
    incq    %rdi
    cmpq    %r12, %rdi
    jne     .L_i3


    /* Epilogue */
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm3, .-mm3
