.section .text
.globl syrk
.type syrk, @function
syrk:
    /* -------------------------------------------------------------
     * Prologue: save callee‑saved registers
     * ----------------------------------------------------------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* -------------------------------------------------------------
     * Argument copy & constant preparation
     *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
     *   rdx = C, rcx = A
     * ----------------------------------------------------------- */
    movq    %rdi, %r12          // r12 = n
    movq    %rsi, %r13          // r13 = m
    movq    %rdx, %r14          // r14 = C (base)
    movq    %rcx, %r15          // r15 = A (base)

    // Byte strides
    movq    %r12, %r10
    shlq    $3, %r10            // r10 = n8 = n * 8
    movq    %r13, %r11
    shlq    $3, %r11            // r11 = m8 = m * 8

    // Broadcast alpha / beta to YMM, keep scalars in XMM
    vbroadcastsd  %xmm0, %ymm2      // ymm2 = alpha (vector)
    vbroadcastsd  %xmm1, %ymm3      // ymm3 = beta  (vector)
    vmovapd       %xmm0, %xmm2      // xmm2 = alpha (scalar)
    // xmm1 already holds beta (scalar)

/* =============================================================
 * PASS 1 :  C_lower_triangle *= beta
 * =========================================================== */
    movq    %r14, %rdi          // rdi = current_C_row
    xorq    %rbx, %rbx          // rbx = i = 0

.Lscale_outer:
    cmpq    %r12, %rbx
    jge     .Lscale_outer_end

    // row_len = i + 1
    movq    %rbx, %rbp
    incq    %rbp                // rbp = row_len

    movq    %rdi, %rsi          // rsi = tmp_ptr

    // ---- vectorised part (4 doubles per iteration) ----
    movq    %rbp, %rax
    shrq    $2, %rax            // rax = vec_count = row_len / 4
    testq   %rax, %rax
    jz      .Lscale_vec_end

.Lscale_vec_loop:
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0     // ymm0 *= beta
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    decq    %rax
    jnz     .Lscale_vec_loop

.Lscale_vec_end:
    // ---- scalar remainder (row_len % 4) ----
    andq    $3, %rbp            // rbp = rem
    testq   %rbp, %rbp
    jz      .Lscale_rem_end

.Lscale_rem_loop:
    vmovsd  (%rsi), %xmm0
    vmulsd  %xmm1, %xmm0, %xmm0     // xmm0 *= beta (scalar)
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rbp
    jnz     .Lscale_rem_loop

.Lscale_rem_end:
    addq    %r10, %rdi          // current_C_row += n8
    incq    %rbx
    jmp     .Lscale_outer

.Lscale_outer_end:

/* =============================================================
 * PASS 2 :  C_lower_triangle += alpha * A * A^T
 * =========================================================== */
    movq    %r14, %rdi          // rdi = c_row_i  (C base for row i)
    movq    %r15, %r8           // r8  = row_i    (A base for row i)
    xorq    %rbx, %rbx          // rbx = i = 0

.Lupdate_outer:
    cmpq    %r12, %rbx
    jge     .Lupdate_outer_end

    movq    %r15, %r9           // r9 = row_j (A base for row j)
    xorq    %rbp, %rbp          // rbp = j = 0

.Lupdate_inner:
    cmpq    %rbx, %rbp
    jg      .Lupdate_inner_end

    // ----- dot product of row_i (r8) and row_j (r9), length m (r13) -----
    vxorpd  %ymm4, %ymm4, %ymm4         // ymm4 = accumulator = 0

    movq    %r13, %rcx          // rcx = k = m
    movq    %r8, %rax           // rax = tmp_i
    movq    %r9, %rdx           // rdx = tmp_j

    // ---- vector loop (4 doubles) ----
    movq    %rcx, %rsi
    shrq    $2, %rsi            // rsi = vec_count = m / 4
    testq   %rsi, %rsi
    jz      .Ldot_vec_end

.Ldot_vec_loop:
    vmovupd (%rax), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm0     // ymm0 = ymm0 * ymm1
    vaddpd  %ymm0, %ymm4, %ymm4     // ymm4 += ymm0
    addq    $32, %rax
    addq    $32, %rdx
    decq    %rsi
    jnz     .Ldot_vec_loop

.Ldot_vec_end:
    // ---- scalar remainder (m % 4) ----
    andq    $3, %rcx            // rcx = rem
    testq   %rcx, %rcx
    jz      .Ldot_rem_end

.Ldot_rem_loop:
    vmovsd  (%rax), %xmm0
    vmovsd  (%rdx), %xmm5
    vmulsd  %xmm5, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4         // accumulate into low lane of ymm4
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ldot_rem_loop

.Ldot_rem_end:
    // ---- horizontal sum of ymm4 -> xmm4 ----
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4         // xmm4[0] = sum of 4 elements

    // ---- multiply by alpha ----
    vmulsd  %xmm2, %xmm4, %xmm4         // xmm4 *= alpha (scalar)

    // ---- C[i*n + j] += xmm4 ----
    leaq    (%rdi, %rbp, 8), %rcx       // rcx = &C[i*n + j]
    vmovsd  (%rcx), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx)

    // ---- next j ----
    addq    %r11, %r9           // row_j += m8
    incq    %rbp
    jmp     .Lupdate_inner

.Lupdate_inner_end:
    // ---- next i ----
    addq    %r11, %r8           // row_i += m8
    addq    %r10, %rdi          // c_row_i += n8
    incq    %rbx
    jmp     .Lupdate_outer

.Lupdate_outer_end:

/* -------------------------------------------------------------
 * Epilogue
 * ----------------------------------------------------------- */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
