/* mm3.S - Matrix multiplication chain: G = (A*B) * (C*D) */
/* Using AVX2 (no AVX-512, no FMA) */

.text
.globl mm3

/* Stack frame layout after prologue:
 * We save callee-saved registers RBX, R12-R15 and RBP.
 * Then allocate 96 bytes for parameter storage at (%rsp).
 * Offsets from %rsp for parameters:
 */
.set NI_OFF,   0
.set NJ_OFF,   8
.set NK_OFF,  16
.set NL_OFF,  24
.set NM_OFF,  32
.set E_OFF,   40
.set A_OFF,   48
.set B_OFF,   56
.set F_OFF,   64
.set C_OFF,   72
.set D_OFF,   80
.set G_OFF,   88

/* Macro for matrix multiplication C = A * B
 * Input registers (caller-saved, not modified by macro):
 *   %rdi = M (rows of A and C)
 *   %rsi = N (cols of B and C)
 *   %rdx = K (cols of A / rows of B)
 *   %rcx = A (base pointer)
 *   %r8  = B (base pointer)
 *   %r9  = C (base pointer)
 * Clobbers: %rbx, %rbp, %r10, %r11, %r12, %r13, %r14, %r15, %rax,
 *           %ymm0-%ymm8
 */
.macro MATMUL
    /* Compute N*8 and K*8 */
    mov    %rsi, %r10
    shl    $3, %r10            /* %r10 = N8 = N*8 */
    mov    %rdx, %r11
    shl    $3, %r11            /* %r11 = K8 = K*8 */

    /* Row pointers for A and C */
    mov    %rcx, %r13          /* %r13 = A_row_ptr */
    mov    %r9,  %r14          /* %r14 = C_row_ptr */

    xor    %rbx, %rbx          /* i = 0 */
i_loop\@:
    cmp    %rdi, %rbx
    jge    i_end\@

    xor    %rbp, %rbp          /* j_base = 0 */

/* Process columns in chunks of 16 (4 YMM registers) */
j_loop_16\@:
    cmp    %rsi, %rbp
    jge    j_loop_4\@

    lea    16(%rbp), %rax
    cmp    %rsi, %rax
    jg     j_loop_4\@          /* not enough for 16 columns */

    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    mov    %r8, %r15           /* %r15 = B_row_ptr */

    xor    %r12, %r12          /* k = 0 */
k_loop\@:
    cmp    %rdx, %r12
    jge    k_end\@

    /* Load A[i][k] and broadcast */
    vmovsd (%r13, %r12, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    /* Load four chunks of B[k][j_base ... j_base+15] */
    vmovupd (%r15, %rbp, 8), %ymm5
    vmovupd 32(%r15, %rbp, 8), %ymm6
    vmovupd 64(%r15, %rbp, 8), %ymm7
    vmovupd 96(%r15, %rbp, 8), %ymm8

    /* Multiply and accumulate (without FMA) */
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0
    vmulpd %ymm4, %ymm6, %ymm6
    vaddpd %ymm6, %ymm1, %ymm1
    vmulpd %ymm4, %ymm7, %ymm7
    vaddpd %ymm7, %ymm2, %ymm2
    vmulpd %ymm4, %ymm8, %ymm8
    vaddpd %ymm8, %ymm3, %ymm3

    add    $1, %r12
    add    %r10, %r15          /* B_row_ptr += N8 */
    jmp    k_loop\@
k_end\@:

    /* Store the four result chunks */
    vmovupd %ymm0, (%r14, %rbp, 8)
    vmovupd %ymm1, 32(%r14, %rbp, 8)
    vmovupd %ymm2, 64(%r14, %rbp, 8)
    vmovupd %ymm3, 96(%r14, %rbp, 8)

    add    $16, %rbp
    jmp    j_loop_16\@

/* Process remaining columns in chunks of 4 */
j_loop_4\@:
    cmp    %rsi, %rbp
    jge    j_loop_1\@

    lea    4(%rbp), %rax
    cmp    %rsi, %rax
    jg     j_loop_1\@

    vxorpd %ymm0, %ymm0, %ymm0
    mov    %r8, %r15
    xor    %r12, %r12
k_loop_4\@:
    cmp    %rdx, %r12
    jge    k_end_4\@
    vmovsd (%r13, %r12, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vmovupd (%r15, %rbp, 8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0
    add    $1, %r12
    add    %r10, %r15
    jmp    k_loop_4\@
k_end_4\@:
    vmovupd %ymm0, (%r14, %rbp, 8)
    add    $4, %rbp
    jmp    j_loop_4\@

/* Process final 1-3 columns with scalar code */
j_loop_1\@:
    cmp    %rsi, %rbp
    jge    j_end\@

    vxorpd %xmm0, %xmm0, %xmm0
    mov    %r8, %r15
    xor    %r12, %r12
k_loop_1\@:
    cmp    %rdx, %r12
    jge    k_end_1\@
    vmovsd (%r13, %r12, 8), %xmm1
    vmulsd (%r15, %rbp, 8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add    $1, %r12
    add    %r10, %r15
    jmp    k_loop_1\@
k_end_1\@:
    vmovsd %xmm0, (%r14, %rbp, 8)
    add    $1, %rbp
    jmp    j_loop_1\@

j_end\@:
    /* Advance to next row */
    add    %r11, %r13          /* A_row_ptr += K8 */
    add    %r10, %r14          /* C_row_ptr += N8 */
    add    $1, %rbx
    jmp    i_loop\@

i_end\@:
.endm

mm3:
    /* Prologue: save callee-saved registers and set up stack frame */
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $96, %rsp           /* space for 12 parameters (8 bytes each) */

    /* Save register parameters (first 6) */
    mov    %rdi, NI_OFF(%rsp)      /* ni */
    mov    %rsi, NJ_OFF(%rsp)      /* nj */
    mov    %rdx, NK_OFF(%rsp)      /* nk */
    mov    %rcx, NL_OFF(%rsp)      /* nl */
    mov    %r8,  NM_OFF(%rsp)      /* nm */
    mov    %r9,  E_OFF(%rsp)       /* E */

    /* Save stack parameters (7th through 12th) */
    /* After pushes, they are at fixed offsets from %rbp:
     * A: 56(%rbp), B: 64(%rbp), F: 72(%rbp),
     * C: 80(%rbp), D: 88(%rbp), G: 96(%rbp) */
    mov    56(%rbp), %rax
    mov    %rax, A_OFF(%rsp)
    mov    64(%rbp), %rax
    mov    %rax, B_OFF(%rsp)
    mov    72(%rbp), %rax
    mov    %rax, F_OFF(%rsp)
    mov    80(%rbp), %rax
    mov    %rax, C_OFF(%rsp)
    mov    88(%rbp), %rax
    mov    %rax, D_OFF(%rsp)
    mov    96(%rbp), %rax
    mov    %rax, G_OFF(%rsp)

    /* ------------------------------------------------------------------
     * 1) E = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
     * ------------------------------------------------------------------ */
    mov    NI_OFF(%rsp), %rdi      /* M = ni */
    mov    NJ_OFF(%rsp), %rsi      /* N = nj */
    mov    NK_OFF(%rsp), %rdx      /* K = nk */
    mov    A_OFF(%rsp),  %rcx      /* A */
    mov    B_OFF(%rsp),  %r8       /* B */
    mov    E_OFF(%rsp),  %r9       /* E (output) */
    MATMUL

    /* ------------------------------------------------------------------
     * 2) F = C * D   (nj x nm) * (nm x nl) -> (nj x nl)
     * ------------------------------------------------------------------ */
    mov    NJ_OFF(%rsp), %rdi      /* M = nj */
    mov    NL_OFF(%rsp), %rsi      /* N = nl */
    mov    NM_OFF(%rsp), %rdx      /* K = nm */
    mov    C_OFF(%rsp),  %rcx      /* C */
    mov    D_OFF(%rsp),  %r8       /* D */
    mov    F_OFF(%rsp),  %r9       /* F (output) */
    MATMUL

    /* ------------------------------------------------------------------
     * 3) G = E * F   (ni x nj) * (nj x nl) -> (ni x nl)
     * ------------------------------------------------------------------ */
    mov    NI_OFF(%rsp), %rdi      /* M = ni */
    mov    NL_OFF(%rsp), %rsi      /* N = nl */
    mov    NJ_OFF(%rsp), %rdx      /* K = nj */
    mov    E_OFF(%rsp),  %rcx      /* E */
    mov    F_OFF(%rsp),  %r8       /* F */
    mov    G_OFF(%rsp),  %r9       /* G (output) */
    MATMUL

    /* Epilogue: restore registers and return */
    add    $96, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
