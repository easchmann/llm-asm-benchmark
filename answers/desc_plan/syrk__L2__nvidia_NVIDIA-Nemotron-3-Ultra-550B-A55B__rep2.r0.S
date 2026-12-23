/* 
 * SYRK: C = alpha * A * A^T + beta * C  (lower triangle only)
 * 
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 * 
 * Calling convention: System V AMD64
 *   n       -> RDI
 *   m       -> RSI
 *   alpha   -> XMM0
 *   beta    -> XMM1
 *   C       -> RDX
 *   A       -> RCX
 */

.text
.globl syrk
.type  syrk, @function
.align 32

syrk:
    /* ---- Prologue: save callee-saved registers ---- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---- Register assignment ---- */
    movq    %rdi, %rbx        /* RBX = n */
    movq    %rsi, %rbp        /* RBP = m */
    movq    %rdx, %r14        /* R14 = base_C */
    movq    %rcx, %r15        /* R15 = base_A */

    /* Broadcast alpha and beta to YMM registers for vectorized multiply */
    vbroadcastsd  %xmm0, %ymm0        /* YMM0 = [alpha, alpha, alpha, alpha] */
    vbroadcastsd  %xmm1, %ymm1        /* YMM1 = [beta,  beta,  beta,  beta]  */

    /* Strides in bytes */
    movq    %rbp, %r10
    shlq    $3, %r10                /* R10 = m * 8  (stride_A) */
    movq    %rbx, %r11
    shlq    $3, %r11                /* R11 = n * 8  (stride_C) */

    /* Initial row pointers for i = 0 */
    movq    %r15, %r8               /* R8  = A_i_ptr = base_A */
    movq    %r14, %r9               /* R9  = C_i_base = base_C */
    xorq    %r12, %r12              /* R12 = i = 0 */

.outer_loop:
    /* Inner loop: j = 0 .. i */
    movq    %r15, %rsi              /* RSI = A_j_ptr = base_A */
    movq    %r9,  %rdi              /* RDI = C_ij_ptr = C_i_base */
    xorq    %r13, %r13              /* R13 = j = 0 */

.inner_loop:
    /* ---- Compute dot product of row i (R8) and row j (RSI) ---- */
    vxorpd  %ymm2, %ymm2, %ymm2     /* Clear vector accumulator */

    /* Vectorized part: process 4 doubles per iteration */
    movq    %r8,  %rax              /* Temp pointer for A[i][k] */
    movq    %rsi, %rcx              /* Temp pointer for A[j][k] */
    movq    %rbp, %rdx
    shrq    $2, %rdx                /* RDX = m / 4 */
    testq   %rdx, %rdx
    jz      .vector_done

.vector_loop:
    vmovupd (%rax), %ymm3           /* Load 4 doubles from A[i] */
    vmovupd (%rcx), %ymm4           /* Load 4 doubles from A[j] */
    vmulpd  %ymm3, %ymm4, %ymm5     /* Multiply */
    vaddpd  %ymm5, %ymm2, %ymm2     /* Accumulate */
    addq    $32, %rax               /* Advance by 4*8 bytes */
    addq    $32, %rcx
    decq    %rdx
    jnz     .vector_loop

.vector_done:
    /* Horizontal sum of YMM2 -> XMM2 (low 64 bits hold total sum) */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd       %xmm3, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm2   /* xmm2[0] = sum of all 4 elements */

    /* Remainder loop: handle m % 4 elements */
    movq    %rbp, %rdx
    andq    $3, %rdx                /* RDX = m & 3 */
    testq   %rdx, %rdx
    jz      .remainder_done

    movq    %rbp, %rax
    andq    $-4, %rax               /* m & ~3 */
    shlq    $3, %rax                /* Byte offset to remainder start */
    xorq    %rcx, %rcx              /* Index 0..RDX-1 */

.remainder_loop:
    movsd   (%r8,%rax,%rcx,8), %xmm3    /* A[i][k] */
    mulsd   (%rsi,%rax,%rcx,8), %xmm3   /* * A[j][k] */
    addsd   %xmm3, %xmm2                /* Add to scalar sum */
    incq    %rcx
    decq    %rdx
    jnz     .remainder_loop

.remainder_done:
    /* %xmm2 now holds the complete dot product */
    mulsd   %xmm0, %xmm2                /* alpha * dot */

    /* C[i][j] = beta * C[i][j] + alpha * dot */
    movsd   (%rdi), %xmm3               /* Load C[i][j] */
    mulsd   %xmm1, %xmm3                /* beta * C[i][j] */
    addsd   %xmm2, %xmm3                /* + alpha*dot */
    movsd   %xmm3, (%rdi)               /* Store back */

    /* Advance inner loop pointers */
    addq    %r10, %rsi                  /* A_j_ptr += stride_A */
    addq    $8, %rdi                    /* C_ij_ptr += 8 */
    incq    %r13
    cmpq    %r12, %r13
    jle     .inner_loop

    /* Advance outer loop pointers */
    addq    %r10, %r8                   /* A_i_ptr += stride_A */
    addq    %r11, %r9                   /* C_i_base += stride_C */
    incq    %r12
    cmpq    %rbx, %r12
    jl      .outer_loop

    /* ---- Epilogue ---- */
    vzeroupper                          /* Clean upper YMM state */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size syrk, .-syrk
