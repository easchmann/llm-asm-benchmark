/* syrk.S - Compute alpha*A*A^T + beta*C for lower triangle of C */
#include <sys/asm.h>

.globl syrk
.type syrk, @function
syrk:
    /* Save callee-saved registers we will use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    /* Arguments:
       RDI = n, RSI = m, XMM0 = alpha, XMM1 = beta,
       RDX = C, RCX = A
    */
    movq    %rdi, %r10          /* r10 = n */
    movq    %rsi, %r11          /* r11 = m */

    /* Compute m_vec = m & -4 (largest multiple of 4 <= m) */
    movq    %r11, %rax
    andq    $-4, %rax
    movq    %rax, %r13          /* r13 = m_vec */

    /* Outer loop over i */
    xorq    %r8, %r8            /* i = 0 */
.L_i_loop:
    cmpq    %r8, %r10
    jge     .L_i_done

    /* Compute i_m8 = i * m * 8 */
    movq    %r8, %rax
    imulq   %r11, %rax
    shlq    $3, %rax
    movq    %rax, %rbx          /* rbx = i_m8 */

    /* Compute i_n8 = i * n * 8 */
    movq    %r8, %rax
    imulq   %r10, %rax
    shlq    $3, %rax
    movq    %rax, %r12          /* r12 = i_n8 */

    /* Inner loop over j = 0 .. i */
    xorq    %r9, %r9            /* j = 0 */
.L_j_loop:
    cmpq    %r9, %r8
    jl      .L_j_done           /* if j > i, exit inner loop */

    /* Compute j_m8 = j * m * 8 */
    movq    %r9, %rax
    imulq   %r11, %rax
    shlq    $3, %rax            /* rax = j_m8 */

    /* Dot product of row i and row j of A */
    vxorpd  %ymm4, %ymm4, %ymm4 /* clear vector accumulator */

    /* Vectorized loop over k (step 4) */
    xorq    %rdi, %rdi          /* k = 0 */
.L_k_vec_loop:
    cmpq    %rdi, %r13
    jge     .L_k_vec_done

    /* Load A[i][k..k+3] */
    leaq    (%rcx, %rbx, 1), %rsi
    leaq    (%rsi, %rdi, 8), %rsi
    vmovupd (%rsi), %ymm5

    /* Load A[j][k..k+3] */
    leaq    (%rcx, %rax, 1), %rsi
    leaq    (%rsi, %rdi, 8), %rsi
    vmovupd (%rsi), %ymm6

    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    addq    $4, %rdi
    jmp     .L_k_vec_loop
.L_k_vec_done:

    /* Horizontal sum of ymm4 -> xmm4 */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4  /* xmm4[63:0] now holds sum */

    /* Remainder loop for k = m_vec .. m-1 */
    movq    %r13, %rdi          /* k = m_vec */
.L_k_rem_loop:
    cmpq    %rdi, %r11
    jge     .L_k_rem_done

    /* Load A[i][k] */
    leaq    (%rcx, %rbx, 1), %rsi
    leaq    (%rsi, %rdi, 8), %rsi
    vmovsd  (%rsi), %xmm5

    /* Load A[j][k] */
    leaq    (%rcx, %rax, 1), %rsi
    leaq    (%rsi, %rdi, 8), %rsi
    vmovsd  (%rsi), %xmm6

    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    incq    %rdi
    jmp     .L_k_rem_loop
.L_k_rem_done:

    /* Multiply dot product by alpha */
    vmulsd  %xmm0, %xmm4, %xmm4

    /* Load C[i][j], compute beta*C + alpha*dot, store */
    leaq    (%rdx, %r12, 1), %rsi
    leaq    (%rsi, %r9, 8), %rsi
    vmovsd  (%rsi), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5   /* beta * C[i][j] */
    vaddsd  %xmm4, %xmm5, %xmm5   /* + alpha*dot */
    vmovsd  %xmm5, (%rsi)         /* store */

    incq    %r9
    jmp     .L_j_loop
.L_j_done:

    incq    %r8
    jmp     .L_i_loop
.L_i_done:

    /* Restore callee-saved registers */
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size syrk, .-syrk
