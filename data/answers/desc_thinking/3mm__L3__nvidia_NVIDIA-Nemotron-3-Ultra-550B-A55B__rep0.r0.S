/* mm3.S - Matrix multiplication chain: G = (A*B)*(C*D) using E and F as scratch */
/* System V AMD64 ABI, GNU assembler, AT&T syntax, AVX2 */

.section .text
.globl mm3
.type mm3, @function

/* Macro for matrix multiplication C = A * B
 * Inputs (caller-saved, clobbered):
 *   rdi = M (rows of A and C)
 *   rsi = N (cols of B and C)
 *   rdx = K (cols of A / rows of B)
 *   r8  = A (double*)
 *   r9  = B (double*)
 *   r10 = C (double* output)
 * Uses temporaries (callee-saved rbx, r12-r15 saved by caller):
 *   rbx = i, rcx = k, rax = j, r11 = baseC_i, r12 = baseA_i,
 *   r13 = baseB_k, r14 = remainder count, r15 = vec_limit (N & -4)
 * Vector registers: ymm0-ymm2, xmm3 */
.macro MATMUL
    /* Compute vector limit (largest multiple of 4 <= N) */
    movq    %rsi, %r15
    andq    $-4, %r15

    vxorpd  %ymm0, %ymm0, %ymm0          // zero vector

    /* Outer loop over i (rows of A/C) */
    xorq    %rbx, %rbx
.L_outer_i\@:
    cmpq    %rdi, %rbx
    jge     .L_outer_i_end\@

    /* baseC_i = C + i * N * 8 */
    movq    %rbx, %rax
    imulq   %rsi, %rax
    leaq    (%r10,%rax,8), %r11

    /* baseA_i = A + i * K * 8 */
    movq    %rbx, %rax
    imulq   %rdx, %rax
    leaq    (%r8,%rax,8), %r12

    /* Zero row i of C */
    xorq    %rcx, %rcx
.L_zero_vec\@:
    cmpq    %r15, %rcx
    jge     .L_zero_vec_end\@
    vmovupd %ymm0, (%r11,%rcx,8)
    addq    $4, %rcx
    jmp     .L_zero_vec\@
.L_zero_vec_end\@:
    movq    %rsi, %rax
    subq    %r15, %rax
    testq   %rax, %rax
    jz      .L_zero_done\@
.L_zero_scalar\@:
    vmovsd  %xmm0, (%r11,%rcx,8)
    addq    $1, %rcx
    decq    %rax
    jnz     .L_zero_scalar\@
.L_zero_done\@:

    /* Loop over k (columns of A / rows of B) */
    xorq    %rcx, %rcx
.L_k_loop\@:
    cmpq    %rdx, %rcx
    jge     .L_k_loop_end\@

    /* Load scalar a = A[i*K + k] and broadcast */
    vmovsd  (%r12,%rcx,8), %xmm3
    vbroadcastsd %xmm3, %ymm2

    /* baseB_k = B + k * N * 8 */
    movq    %rcx, %rax
    imulq   %rsi, %rax
    leaq    (%r9,%rax,8), %r13

    /* Vectorized inner loop over j (columns of B/C) */
    xorq    %rax, %rax
.L_j_vec\@:
    cmpq    %r15, %rax
    jge     .L_j_vec_end\@
    vmovupd (%r13,%rax,8), %ymm0     // load b_vec
    vmovupd (%r11,%rax,8), %ymm1     // load c_vec
    vmulpd  %ymm2, %ymm0, %ymm0      // a * b_vec
    vaddpd  %ymm1, %ymm0, %ymm0      // c_vec += a*b_vec
    vmovupd %ymm0, (%r11,%rax,8)     // store c_vec
    addq    $4, %rax
    jmp     .L_j_vec\@
.L_j_vec_end\@:

    /* Scalar remainder */
    movq    %rsi, %r14
    subq    %r15, %r14
    testq   %r14, %r14
    jz      .L_j_done\@
.L_j_scalar\@:
    vmovsd  (%r13,%rax,8), %xmm0     // b
    vmovsd  (%r11,%rax,8), %xmm1     // c
    vmulsd  %xmm3, %xmm0, %xmm0      // a * b
    vaddsd  %xmm1, %xmm0, %xmm0      // c += a*b
    vmovsd  %xmm0, (%r11,%rax,8)     // store
    addq    $1, %rax
    decq    %r14
    jnz     .L_j_scalar\@
.L_j_done\@:

    addq    $1, %rcx
    jmp     .L_k_loop\@
.L_k_loop_end\@:

    addq    $1, %rbx
    jmp     .L_outer_i\@
.L_outer_i_end\@:
.endm

mm3:
    /* Prologue: save callee-saved registers */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save register arguments (first 6) to stack frame (negative offsets) */
    movq    %rdi, -48(%rbp)   // ni
    movq    %rsi, -56(%rbp)   // nj
    movq    %rdx, -64(%rbp)   // nk
    movq    %rcx, -72(%rbp)   // nl
    movq    %r8,  -80(%rbp)   // nm
    movq    %r9,  -88(%rbp)   // E

    /* Stack arguments (7th..12th) are at fixed positive offsets from rbp:
     * 16(%rbp)=A, 24(%rbp)=B, 32(%rbp)=F, 40(%rbp)=C, 48(%rbp)=D, 56(%rbp)=G */

    /* ---- 1) E = A * B  (ni x nk) * (nk x nj) -> E (ni x nj) ---- */
    movq    -48(%rbp), %rdi   // M = ni
    movq    -56(%rbp), %rsi   // N = nj
    movq    -64(%rbp), %rdx   // K = nk
    movq    16(%rbp),  %r8    // A
    movq    24(%rbp),  %r9    // B
    movq    -88(%rbp), %r10   // E
    MATMUL

    /* ---- 2) F = C * D  (nj x nm) * (nm x nl) -> F (nj x nl) ---- */
    movq    -56(%rbp), %rdi   // M = nj
    movq    -80(%rbp), %rdx   // K = nm
    movq    -72(%rbp), %rsi   // N = nl
    movq    40(%rbp),  %r8    // C
    movq    48(%rbp),  %r9    // D
    movq    32(%rbp),  %r10   // F
    MATMUL

    /* ---- 3) G = E * F  (ni x nj) * (nj x nl) -> G (ni x nl) ---- */
    movq    -48(%rbp), %rdi   // M = ni
    movq    -56(%rbp), %rdx   // K = nj
    movq    -72(%rbp), %rsi   // N = nl
    movq    -88(%rbp), %r8    // E
    movq    32(%rbp),  %r9    // F
    movq    56(%rbp),  %r10   // G
    MATMUL

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
