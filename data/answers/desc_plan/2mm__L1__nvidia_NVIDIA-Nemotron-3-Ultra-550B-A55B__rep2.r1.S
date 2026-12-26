/* mm2.S - Double-precision matrix multiplication with scaling
 * Computes:
 *   tmp = alpha * A * B   (A: ni x nk, B: nk x nj, tmp: ni x nj)
 *   D   = beta * D + tmp * C  (C: nj x nl, D: ni x nl)
 * All matrices row-major. GNU assembler, AT&T syntax, x86-64 System V ABI.
 * Uses AVX2 (256-bit YMM registers). No AVX-512.
 */

    .section .text
    .globl  mm2
    .type   mm2, @function
    .align  16

mm2:
    /* -------------------------------------------------------------
     * Prologue: save callee-saved registers (RBX, RBP, R12-R15)
     * Stack after 6 pushes: 48 bytes. Original RSP+8 = B, +16 = C, +24 = D
     * After pushes: B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
     * ----------------------------------------------------------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load stack arguments (B, C, D) */
    movq    56(%rsp), %r15        /* B (7th arg) */
    /* Save nl (in %rcx) to red zone before overwriting %rcx */
    movq    %rcx, -8(%rsp)        /* nl */

    /* Move register arguments to callee-saved registers */
    movq    %rdi, %rbx            /* ni  */
    movq    %rsi, %rbp            /* nj  */
    movq    %rdx, %r12            /* nk  */
    movq    %r8,  %r13            /* tmp */
    movq    %r9,  %r14            /* A   */
    /* alpha in %xmm0, beta in %xmm1 */

    /* Broadcast alpha for first kernel */
    vbroadcastsd  %xmm0, %ymm0    /* %ymm0 = alpha */

    /* -------------------------------------------------------------
     * Precompute constants for first kernel (tmp = alpha * A * B)
     * %r10 = nj * 8       (tmp row stride, B row stride)
     * %r11 = nk * 8       (A row stride)
     * %r9  = nj >> 2      (vector count per row)
     * ----------------------------------------------------------- */
    movq    %rbp, %rax
    shlq    $3, %rax
    movq    %rax, %r10            /* %r10 = nj*8 */

    movq    %r12, %rax
    shlq    $3, %rax
    movq    %rax, %r11            /* %r11 = nk*8 */

    movq    %rbp, %r9
    shrq    $2, %r9               /* %r9 = vec_count_nj */

    /* -------------------------------------------------------------
     * First kernel: outer loop over i (0 .. ni-1)
     * Use %rax as i counter (caller-saved, free)
     * %r13 = tmp_row pointer, %r14 = A_row pointer
     * ----------------------------------------------------------- */
    movq    %rbx, %rax            /* i counter = ni */

.L_i_loop_1:
    /* ---- Zero tmp_row (%r13) ---- */
    vxorpd  %ymm5, %ymm5, %ymm5   /* zero vector */
    movq    %r9, %rdx             /* vector counter */
    testq   %rdx, %rdx
    jz      .L_zero_scl
    xorq    %rdi, %rdi            /* byte offset */
.L_zero_vec:
    vmovupd %ymm5, (%r13,%rdi)
    addq    $32, %rdi
    decq    %rdx
    jnz     .L_zero_vec

    /* Scalar remainder for zeroing */
.L_zero_scl:
    /* %rdi already = vec_bytes_nj if vec loop ran, else 0 */
    cmpq    %rdi, %r10
    jge     .L_zero_done
.L_zero_scl_loop:
    vmovq   %xmm5, (%r13,%rdi)
    addq    $8, %rdi
    cmpq    %rdi, %r10
    jg      .L_zero_scl_loop
.L_zero_done:

    /* ---- k loop (0 .. nk-1) ---- */
    movq    %r12, %rdx            /* k counter = nk */
    movq    %r15, %rsi            /* B_row = B base */
    movq    %r14, %r8             /* A_ptr = A_row */

.L_k_loop_1:
    /* a = alpha * A_ptr[0] */
    vmovsd  (%r8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2   /* multiply by alpha */
    vbroadcastsd %xmm2, %ymm2     /* %ymm2 = a_vec */

    /* Vectorized j loop (step 4) */
    movq    %r9, %rax             /* vec_count_nj */
    testq   %rax, %rax
    jz      .L_scl_j
    xorq    %rdi, %rdi            /* byte offset */
.L_vec_j:
    vmovupd (%rsi,%rdi), %ymm3    /* load B[k][j..j+3] */
    vmovupd (%r13,%rdi), %ymm4    /* load tmp[i][j..j+3] */
    vmulpd  %ymm2, %ymm3, %ymm3   /* a_vec * B */
    vaddpd  %ymm4, %ymm3, %ymm3   /* accumulate */
    vmovupd %ymm3, (%r13,%rdi)    /* store */
    addq    $32, %rdi
    decq    %rax
    jnz     .L_vec_j

    /* Scalar remainder for j */
.L_scl_j:
    /* %rdi already = vec_bytes_nj */
    cmpq    %rdi, %r10
    jge     .L_scl_j_done
.L_scl_j_loop:
    vmovsd  (%rsi,%rdi), %xmm3
    vmovsd  (%r13,%rdi), %xmm4
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%rdi)
    addq    $8, %rdi
    cmpq    %rdi, %r10
    jg      .L_scl_j_loop
.L_scl_j_done:

    /* Next k */
    addq    $8, %r8               /* A_ptr += 8 */
    addq    %r10, %rsi            /* B_row += nj*8 */
    decq    %rdx
    jnz     .L_k_loop_1

    /* Next i */
    addq    %r10, %r13            /* tmp_row += nj*8 */
    addq    %r11, %r14            /* A_row   += nk*8 */
    decq    %rax
    jnz     .L_i_loop_1

    /* -------------------------------------------------------------
     * Second kernel: D = beta * D + tmp * C
     * Load C and D from stack, restore nl, set up constants
     * ----------------------------------------------------------- */
    movq    64(%rsp), %r14        /* C */
    movq    72(%rsp), %r15        /* D */
    movq    -8(%rsp), %r12        /* nl (saved in red zone) */
    /* %rbx=ni, %rbp=nj, %r13=tmp already set */

    /* Precompute constants for second kernel */
    movq    %r12, %rax
    shlq    $3, %rax
    movq    %rax, %r11            /* %r11 = nl*8 */
    movq    %r12, %r9
    shrq    $2, %r9               /* %r9 = vec_count_nl */
    vbroadcastsd %xmm1, %ymm0     /* %ymm0 = broadcast(beta) */

    /* -------------------------------------------------------------
     * Outer loop over i (0 .. ni-1)
     * %rax = i counter, %rsi = D_row, %rdi = tmp_row
     * ----------------------------------------------------------- */
    movq    %rbx, %rax            /* i counter = ni */
    movq    %r15, %rsi            /* D_row = D base */
    movq    %r13, %rdi            /* tmp_row = tmp base */

.L_i_loop_2:
    /* ---- Scale D_row by beta ---- */
    movq    %r9, %rdx             /* vec_count_nl */
    testq   %rdx, %rdx
    jz      .L_scale_scl
    xorq    %rcx, %rcx            /* byte offset */
.L_scale_vec:
    vmovupd (%rsi,%rcx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx)
    addq    $32, %rcx
    decq    %rdx
    jnz     .L_scale_vec

    /* Scalar remainder for scaling */
.L_scale_scl:
    /* %rcx already = vec_bytes_nl */
    cmpq    %rcx, %r11
    jge     .L_scale_done
.L_scale_scl_loop:
    vmovsd  (%rsi,%rcx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rcx)
    addq    $8, %rcx
    cmpq    %rcx, %r11
    jg      .L_scale_scl_loop
.L_scale_done:

    /* ---- k loop (0 .. nj-1) ---- */
    movq    %rbp, %r12            /* k counter = nj (reuse %r12) */
    movq    %r14, %r8             /* C_row = C base */
    movq    %rdi, %rcx            /* tmp_ptr = tmp_row */

.L_k_loop_2:
    /* t = tmp_ptr[0] */
    vmovsd  (%rcx), %xmm2
    vbroadcastsd %xmm2, %ymm2     /* %ymm2 = t_vec */

    /* Vectorized j loop over nl (step 4) */
    movq    %r9, %rdx             /* vec_count_nl */
    testq   %rdx, %rdx
    jz      .L_scl_accum
    xorq    %r10, %r10            /* byte offset (overwrites %r10, will recompute later) */
.L_vec_accum:
    vmovupd (%r8,%r10), %ymm3     /* load C[k][j..j+3] */
    vmovupd (%rsi,%r10), %ymm4    /* load D[i][j..j+3] */
    vmulpd  %ymm2, %ymm3, %ymm3   /* t_vec * C */
    vaddpd  %ymm4, %ymm3, %ymm3   /* accumulate */
    vmovupd %ymm3, (%rsi,%r10)    /* store */
    addq    $32, %r10
    decq    %rdx
    jnz     .L_vec_accum

    /* Scalar remainder for j */
.L_scl_accum:
    /* %r10 already = vec_bytes_nl */
    cmpq    %r10, %r11
    jge     .L_scl_accum_done
.L_scl_accum_loop:
    vmovsd  (%r8,%r10), %xmm3
    vmovsd  (%rsi,%r10), %xmm4
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi,%r10)
    addq    $8, %r10
    cmpq    %r10, %r11
    jg      .L_scl_accum_loop
.L_scl_accum_done:

    /* Next k */
    addq    $8, %rcx              /* tmp_ptr += 8 */
    addq    %r11, %r8             /* C_row   += nl*8 */
    decq    %r12
    jnz     .L_k_loop_2

    /* Next i */
    addq    %r11, %rsi            /* D_row  += nl*8 */
    /* Recompute tmp_row stride (nj*8) because %r10 was clobbered */
    movq    %rbp, %r10
    shlq    $3, %r10
    addq    %r10, %rdi            /* tmp_row += nj*8 */
    decq    %rax
    jnz     .L_i_loop_2

    /* -------------------------------------------------------------
     * Epilogue: restore callee-saved registers and return
     * ----------------------------------------------------------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   mm2, .-mm2
