/*
 * gemver implementation in x86-64 assembly using AVX2.
 * Computes:
 *   A = A + u1*v1^T + u2*v2^T
 *   x = x + beta * A^T * y
 *   x = x + z
 *   w = w + alpha * A * x
 */

.section .text
.globl gemver
.type gemver, @function
.align 16
gemver:
    /* Prologue: set up frame pointer and save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load integer/pointer arguments (System V AMD64 ABI) */
    movq    %rdi, %r12        # n
    movq    %rsi, %r13        # A
    movq    %rdx, %r14        # u1
    movq    %rcx, %r15        # v1
    movq    %r8,  %rbx        # u2
    movq    %r9,  %r10        # v2

    /* Save XMM6, XMM7 (callee-saved) and store alpha, beta there */
    subq    $64, %rsp
    vmovupd %xmm6, (%rsp)
    vmovupd %xmm7, 16(%rsp)
    vmovupd %xmm0, %xmm6      # alpha
    vmovupd %xmm1, %xmm7      # beta

    /* Load stack arguments using frame pointer (caller's stack frame) */
    movq    16(%rbp), %r11    # w
    movq    24(%rbp), %r8     # x
    movq    32(%rbp), %r9     # y
    movq    40(%rbp), %rdx    # z

    /* Save x, y, z, w to stack to free registers */
    movq    %r8,  32(%rsp)    # x
    movq    %r9,  40(%rsp)    # y
    movq    %rdx, 48(%rsp)    # z
    movq    %r11, 56(%rsp)    # w

    /* Precompute constants */
    movq    %r12, %rbp
    salq    $3, %rbp          # RBP = row_stride = n*8
    movq    %r12, %r8
    andq    $-4, %r8          # R8 = n_vec (elements)
    movq    %r8,  %rsi
    salq    $3, %rsi          # RSI = n_vec_bytes

    /* ============================================================
     * Step 1: A += u1*v1^T + u2*v2^T
     * ============================================================ */
    movq    %r13, %rdi        # row_ptr = A
    movq    %r14, %rax        # u1_ptr = u1
    /* u2_ptr already in RBX */
    xorq    %rcx, %rcx        # i = 0

.step1_i_loop:
    vmovsd  (%rax), %xmm0
    vmovsd  (%rbx), %xmm1
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1
    xorq    %r9, %r9          # j_offset = 0
    testq   %rsi, %rsi
    jz      .step1_remainder

.step1_vec_loop:
    vmovupd (%r15, %r9), %ymm2        # v1
    vmovupd (%r10, %r9), %ymm3        # v2
    vmovupd (%rdi, %r9), %ymm4        # A row
    vmulpd  %ymm0, %ymm2, %ymm5       # u1_i * v1
    vmulpd  %ymm1, %ymm3, %ymm3       # u2_i * v2
    vaddpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi, %r9)
    addq    $32, %r9
    cmpq    %rsi, %r9
    jl      .step1_vec_loop

.step1_remainder:
    movq    %r8, %r9        # j = n_vec (elements)
.step1_scalar_loop:
    cmpq    %r12, %r9
    jge     .step1_i_loop_end
    vmovsd  (%r15, %r9, 8), %xmm2
    vmovsd  (%r10, %r9, 8), %xmm3
    vmovsd  (%rdi, %r9, 8), %xmm4
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi, %r9, 8)
    incq    %r9
    jmp     .step1_scalar_loop

.step1_i_loop_end:
    addq    %rbp, %rdi      # next row
    addq    $8, %rax        # u1_ptr++
    addq    $8, %rbx        # u2_ptr++
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .step1_i_loop

    /* Restore x, y, z, w */
    movq    32(%rsp), %r8   # x
    movq    40(%rsp), %r9   # y
    movq    48(%rsp), %rdx  # z
    movq    56(%rsp), %r11  # w

    /* ============================================================
     * Step 2: x += beta * A^T * y
     * ============================================================ */
    movq    %r12, %r10
    andq    $-4, %r10
    salq    $3, %r10        # R10 = n_vec_bytes
    movq    %r13, %rdi      # row_ptr = A
    xorq    %rcx, %rcx      # j = 0

.step2_j_loop:
    vmovsd  (%r9, %rcx, 8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0     # beta * y[j]
    vbroadcastsd %xmm0, %ymm0
    xorq    %rsi, %rsi      # i_offset = 0
    testq   %r10, %r10
    jz      .step2_remainder

.step2_vec_loop:
    vmovupd (%r8, %rsi), %ymm1        # x
    vmovupd (%rdi, %rsi), %ymm2       # A row
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r8, %rsi)
    addq    $32, %rsi
    cmpq    %r10, %rsi
    jl      .step2_vec_loop

.step2_remainder:
    movq    %r10, %rsi
    shrq    $3, %rsi        # n_vec elements
.step2_scalar_loop:
    cmpq    %r12, %rsi
    jge     .step2_j_loop_end
    vmovsd  (%r8, %rsi, 8), %xmm1
    vmovsd  (%rdi, %rsi, 8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8, %rsi, 8)
    incq    %rsi
    jmp     .step2_scalar_loop

.step2_j_loop_end:
    addq    %rbp, %rdi      # next row
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .step2_j_loop

    /* ============================================================
     * Step 3: x += z
     * ============================================================ */
    xorq    %rsi, %rsi
    testq   %r10, %r10
    jz      .step3_remainder

.step3_vec_loop:
    vmovupd (%r8, %rsi), %ymm0
    vmovupd (%rdx, %rsi), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8, %rsi)
    addq    $32, %rsi
    cmpq    %r10, %rsi
    jl      .step3_vec_loop

.step3_remainder:
    movq    %r10, %rsi
    shrq    $3, %rsi
.step3_scalar_loop:
    cmpq    %r12, %rsi
    jge     .step3_end
    vmovsd  (%r8, %rsi, 8), %xmm0
    vmovsd  (%rdx, %rsi, 8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8, %rsi, 8)
    incq    %rsi
    jmp     .step3_scalar_loop

.step3_end:

    /* ============================================================
     * Step 4: w += alpha * A * x
     * ============================================================ */
    movq    %r13, %rdi      # row_ptr = A
    xorq    %rcx, %rcx      # i = 0

.step4_i_loop:
    vxorpd  %ymm2, %ymm2, %ymm2   # accumulator = 0
    xorq    %rsi, %rsi      # j_offset = 0
    testq   %r10, %r10
    jz      .step4_hsum_early

.step4_vec_loop:
    vmovupd (%rdi, %rsi), %ymm0    # A row
    vmovupd (%r8, %rsi), %ymm1     # x
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    addq    $32, %rsi
    cmpq    %r10, %rsi
    jl      .step4_vec_loop

.step4_hsum_early:
    /* Horizontal sum of YMM2 to scalar in XMM2 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2

.step4_remainder:
    movq    %r10, %rax
    shrq    $3, %rax        # n_vec elements
    cmpq    %r12, %rax
    jge     .step4_mul_alpha
.step4_scalar_loop:
    vmovsd  (%rdi, %rax, 8), %xmm0
    vmovsd  (%r8, %rax, 8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2
    incq    %rax
    cmpq    %r12, %rax
    jl      .step4_scalar_loop

.step4_mul_alpha:
    vmulsd  %xmm6, %xmm2, %xmm2   # multiply by alpha
    vaddsd  (%r11, %rcx, 8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11, %rcx, 8)

    addq    %rbp, %rdi      # next row
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .step4_i_loop

    /* Epilogue: restore XMM6, XMM7 and stack */
    vmovupd (%rsp), %xmm6
    vmovupd 16(%rsp), %xmm7
    addq    $64, %rsp

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
