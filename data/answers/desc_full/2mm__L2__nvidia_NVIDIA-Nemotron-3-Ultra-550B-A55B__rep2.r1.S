.section .text
.globl mm2
.type mm2, @function
mm2:
    // Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Integer arguments
    movq    %rdi, %rbx        // ni
    movq    %rsi, %rbp        // nj
    movq    %rdx, %r12        // nk
    movq    %rcx, %r13        // nl
    // xmm0 = alpha, xmm1 = beta
    // r8 = tmp, r9 = A
    // Stack arguments (after 6 pushes = 48 bytes)
    movq    56(%rsp), %r14    // B
    movq    64(%rsp), %r15    // C
    movq    72(%rsp), %r10    // D

    // ------------------------------------------------------------
    // Phase 1: tmp = alpha * A * B
    // tmp (r8) is ni x nj, A (r9) is ni x nk, B (r14) is nk x nj
    // ------------------------------------------------------------
    xorq    %rdi, %rdi        // i = 0
.loop_i_p1:
    cmpq    %rbx, %rdi
    jge     .phase1_done

    // tmp_row_i = tmp + i * nj * 8
    movq    %rdi, %r11
    imulq   %rbp, %r11
    salq    $3, %r11
    addq    %r8, %r11         // r11 = tmp_row_i

    // Zero tmp_row_i (nj elements)
    vxorpd  %ymm2, %ymm2, %ymm2
    movq    %rbp, %rcx
    shrq    $2, %rcx          // number of 4-double chunks
    testq   %rcx, %rcx
    jz      .zero_rem_p1
    movq    %r11, %rax        // running pointer
.zero_loop_p1:
    vmovupd %ymm2, (%rax)
    addq    $32, %rax
    decq    %rcx
    jnz     .zero_loop_p1
.zero_rem_p1:
    movq    %rbp, %rcx
    andq    $3, %rcx          // remainder count
    jz      .zero_done_p1
    vxorpd  %xmm2, %xmm2, %xmm2
.rem_zero_loop_p1:
    vmovsd  %xmm2, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .rem_zero_loop_p1
.zero_done_p1:

    // A_row_i = A + i * nk * 8
    movq    %rdi, %rax
    imulq   %r12, %rax
    salq    $3, %rax
    addq    %r9, %rax
    movq    %rax, %r10        // r10 = A_row_i (reuse r10, D not needed yet)

    // k loop
    xorq    %rsi, %rsi        // k = 0
.loop_k_p1:
    cmpq    %r12, %rsi
    jge     .next_i_p1

    // Load A[i][k] * alpha and broadcast to ymm2
    vmovsd  (%r10, %rsi, 8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    // B_row_k = B + k * nj * 8
    movq    %rsi, %rax
    imulq   %rbp, %rax
    salq    $3, %rax
    addq    %r14, %rax        // rax = B_row_k

    // j loop (vectorized by 4)
    xorq    %rdx, %rdx        // j = 0
.loop_j_p1:
    cmpq    %rbp, %rdx
    jge     .next_k_p1

    // Check if 4 elements remain
    leaq    4(%rdx), %rcx
    cmpq    %rbp, %rcx
    jg      .scalar_j_p1

    // Vector load B[k][j:j+3], multiply by alpha*A[i][k], accumulate into tmp
    vmovupd (%rax, %rdx, 8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%r11, %rdx, 8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11, %rdx, 8)

    addq    $4, %rdx
    jmp     .loop_j_p1

.scalar_j_p1:
    // Scalar remainder
    vmovsd  (%rax, %rdx, 8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%r11, %rdx, 8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r11, %rdx, 8)
    incq    %rdx
    cmpq    %rbp, %rdx
    jl      .scalar_j_p1
    jmp     .next_k_p1

.next_k_p1:
    incq    %rsi
    jmp     .loop_k_p1

.next_i_p1:
    incq    %rdi
    jmp     .loop_i_p1

.phase1_done:

    // ------------------------------------------------------------
    // Phase 2: D = tmp * C + beta * D
    // tmp (r8) is ni x nj, C (r15) is nj x nl, D (r10) is ni x nl
    // ------------------------------------------------------------
    // Broadcast beta to ymm5
    vbroadcastsd %xmm1, %ymm5

    xorq    %rdi, %rdi        // i = 0
.loop_i_p2:
    cmpq    %rbx, %rdi
    jge     .phase2_done

    // D_row_i = D + i * nl * 8
    movq    %rdi, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r10, %rax
    movq    %rax, %r11        // r11 = D_row_i

    // tmp_row_i = tmp + i * nj * 8
    movq    %rdi, %rax
    imulq   %rbp, %rax
    salq    $3, %rax
    addq    %r8, %rax
    movq    %rax, %r9         // r9 = tmp_row_i (reuse r9, A not needed)

    // l loop in chunks of 4 (one ymm register)
    xorq    %rdx, %rdx        // l = 0
.loop_l_p2:
    cmpq    %r13, %rdx
    jge     .next_i_p2

    // Check if 4 elements remain
    leaq    4(%rdx), %rcx
    cmpq    %r13, %rcx
    jg      .scalar_l_p2

    // Load D[i][l:l+3] and multiply by beta -> accumulator ymm0
    vmovupd (%r11, %rdx, 8), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0

    // j loop
    xorq    %rsi, %rsi        // j = 0
.loop_j_p2:
    cmpq    %rbp, %rsi
    jge     .store_l_p2

    // Broadcast tmp[i][j]
    vmovsd  (%r9, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    // C_row_j = C + j * nl * 8
    movq    %rsi, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r15, %rax        // rax = C_row_j

    // Load C[j][l:l+3], multiply by tmp, accumulate
    vmovupd (%rax, %rdx, 8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    incq    %rsi
    jmp     .loop_j_p2

.store_l_p2:
    vmovupd %ymm0, (%r11, %rdx, 8)
    addq    $4, %rdx
    jmp     .loop_l_p2

.scalar_l_p2:
    // Scalar remainder for l
    vmovsd  (%r11, %rdx, 8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0

    xorq    %rsi, %rsi        // j = 0
.scalar_j_p2:
    cmpq    %rbp, %rsi
    jge     .scalar_store_l_p2

    vmovsd  (%r9, %rsi, 8), %xmm2
    movq    %rsi, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r15, %rax
    vmovsd  (%rax, %rdx, 8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    incq    %rsi
    jmp     .scalar_j_p2

.scalar_store_l_p2:
    vmovsd  %xmm0, (%r11, %rdx, 8)
    incq    %rdx
    jmp     .loop_l_p2

.next_i_p2:
    incq    %rdi
    jmp     .loop_i_p2

.phase2_done:

    // Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
