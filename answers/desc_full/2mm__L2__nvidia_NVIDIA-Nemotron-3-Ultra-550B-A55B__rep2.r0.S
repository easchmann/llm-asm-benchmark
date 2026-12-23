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

    // Move integer arguments to callee-saved registers
    movq    %rdi, %rbx        // ni
    movq    %rsi, %rbp        // nj
    movq    %rdx, %r12        // nk
    movq    %rcx, %r13        // nl
    // xmm0 = alpha, xmm1 = beta
    // r8 = tmp, r9 = A
    // Load B, C, D from stack (after 6 pushes, rsp+56, rsp+64, rsp+72)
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

    // Compute tmp_row_i = tmp + i * nj * 8
    movq    %rdi, %r11
    imulq   %rbp, %r11
    salq    $3, %r11
    addq    %r8, %r11         // r11 = tmp_row_i (byte pointer)

    // Zero tmp_row_i (nj elements)
    vxorpd  %ymm2, %ymm2, %ymm2
    movq    %rbp, %rcx
    shrq    $2, %rcx          // number of 4-double chunks
    testq   %rcx, %rcx
    jz      .zero_rem_p1
    movq    %r11, %rax        // use rax as running pointer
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

    // Compute A_row_i = A + i * nk * 8 (constant for this i)
    movq    %rdi, %r10
    imulq   %r12, %r10
    salq    $3, %r10
    addq    %r9, %r10         // r10 = A_row_i

    // k loop
    xorq    %rsi, %rsi        // k = 0
.loop_k_p1:
    cmpq    %r12, %rsi
    jge     .next_i_p1

    // Load A[i][k] * alpha and broadcast
    vmovsd  (%r10, %rsi, 8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    // Compute B_row_k = B + k * nj * 8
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
    // Broadcast beta to ymm5 for vector scaling
    vbroadcastsd %xmm1, %ymm5

    xorq    %rdi, %rdi        // i = 0
.loop_i_p2:
    cmpq    %rbx, %rdi
    jge     .phase2_done

    // Compute D_row_i = D + i * nl * 8
    movq    %rdi, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r10, %rax
    movq    %rax, %r11        // r11 = D_row_i

    // Compute tmp_row_i = tmp + i * nj * 8
    movq    %rdi, %rax
    imulq   %rbp, %rax
    salq    $3, %rax
    addq    %r8, %rax
    movq    %rax, %r9         // r9 = tmp_row_i (reuse r9, A not needed)

    // Loop over l in chunks of 16 (4 ymm registers)
    xorq    %rdx, %rdx        // l_chunk = 0 (element index)
.loop_l_chunk_p2:
    cmpq    %r13, %rdx
    jge     .next_i_p2

    // Check if at least 16 elements remain
    leaq    16(%rdx), %rcx
    cmpq    %r13, %rcx
    jg      .remainder_l_p2

    // Load 4 vectors from D, multiply by beta -> accumulators ymm0-ymm3
    vmovupd (%r11, %rdx, 8), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd 32(%r11, %rdx, 8), %ymm1
    vmulpd  %ymm5, %ymm1, %ymm1
    vmovupd 64(%r11, %rdx, 8), %ymm2
    vmulpd  %ymm5, %ymm2, %ymm2
    vmovupd 96(%r11, %rdx, 8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3

    // j loop
    xorq    %rsi, %rsi        // j = 0
.loop_j_p2:
    cmpq    %rbp, %rsi
    jge     .store_chunk_p2

    // Broadcast tmp[i][j]
    vmovsd  (%r9, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    // Compute C_row_j = C + j * nl * 8
    movq    %rsi, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r15, %rax        // rax = C_row_j

    // Load 4 vectors from C_row_j at offset l_chunk, multiply by tmp, accumulate
    vmovupd (%rax, %rdx, 8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0

    vmovupd 32(%rax, %rdx, 8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm1, %ymm1

    vmovupd 64(%rax, %rdx, 8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmovupd 96(%rax, %rdx, 8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm3, %ymm3

    incq    %rsi
    jmp     .loop_j_p2

.store_chunk_p2:
    // Store accumulators to D
    vmovupd %ymm0, (%r11, %rdx, 8)
    vmovupd %ymm1, 32(%r11, %rdx, 8)
    vmovupd %ymm2, 64(%r11, %rdx, 8)
    vmovupd %ymm3, 96(%r11, %rdx, 8)

    addq    $16, %rdx
    jmp     .loop_l_chunk_p2

.remainder_l_p2:
    // Handle remaining l elements (less than 16) with scalar code
    movq    %rdx, %rsi        // rsi = l index
.remainder_l_loop_p2:
    cmpq    %r13, %rsi
    jge     .next_i_p2

    // Load D[i][l] * beta
    vmovsd  (%r11, %rsi, 8), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0

    // Accumulate over j
    xorq    %rcx, %rcx        // j = 0
.remainder_j_loop_p2:
    cmpq    %rbp, %rcx
    jge     .remainder_store_p2

    // tmp[i][j]
    vmovsd  (%r9, %rcx, 8), %xmm2
    // C[j][l]
    movq    %rcx, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    addq    %r15, %rax
    vmovsd  (%rax, %rsi, 8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    incq    %rcx
    jmp     .remainder_j_loop_p2

.remainder_store_p2:
    vmovsd  %xmm0, (%r11, %rsi, 8)
    incq    %rsi
    jmp     .remainder_l_loop_p2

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
