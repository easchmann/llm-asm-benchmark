/*
 * heat3d - 3D heat equation solver with AVX2 vectorization
 * System V AMD64 ABI, GNU Assembler (AT&T syntax)
 */
#include <sys/asm.h>

.section .rodata
.align 32
c_0_125:
    .double 0.125, 0.125, 0.125, 0.125
c_0_25:
    .double 0.25, 0.25, 0.25, 0.25

.section .text
.align 16
.globl heat3d
.type heat3d, @function

heat3d:
    /* ---------- Prologue ---------- */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------- Argument setup ---------- */
    /* RDI = tsteps, RSI = n, RDX = A, RCX = B */
    movq    %rdi, %rbx            /* RBX = tsteps (callee-saved) */
    movq    %rsi, %r12            /* R12 = n (will save to stack) */
    movq    %rdx, %r13            /* R13 = src_global (A) */
    movq    %rcx, %r14            /* R14 = dst_global (B) */

    /* Save n to stack slot -8(%rsp) */
    movq    %r12, -8(%rsp)

    /* Compute strides: stride_j = n*8, stride_i = n*n*8 */
    movq    %r12, %rax
    shlq    $3, %rax              /* rax = n*8 */
    movq    %rax, %r15            /* R15 = stride_j */
    imulq   %r12, %rax            /* rax = n*n*8 */
    movq    %rax, %rbp            /* RBP = stride_i */

    /* Load constants */
    vmovupd c_0_125(%rip), %ymm0  /* ymm0 = 0.125 x4 */
    vmovupd c_0_25(%rip),  %ymm1  /* ymm1 = 0.25  x4 */

    /* ---------- Outer time-step loop ---------- */
.L_tstep_loop:
    /* ----- Step 1: src = R13 (A), dst = R14 (B) ----- */
    call    compute_step          /* Inlined via macro-like structure, see below */
    /* Swap src/dst */
    movq    %r13, %rax
    movq    %r14, %r13
    movq    %rax, %r14

    /* ----- Step 2: src = R13 (B), dst = R14 (A) ----- */
    call    compute_step
    /* Swap back */
    movq    %r13, %rax
    movq    %r14, %r13
    movq    %rax, %r14

    decq    %rbx
    jnz     .L_tstep_loop

    /* ---------- Epilogue ---------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ================================================================
 * compute_step: inlined body for one src->dst update
 * Clobbers: RAX, RCX, RDX, RSI, RDI, R8-R11, YMM0-YMM15
 * Preserves: RBX, RBP, R13, R14, R15, R12 (n restored from stack)
 * Stack slots used (relative to RSP after pushes):
 *   -8  : n
 *  -16  : dst_ij_i_base
 *  -24  : src_im1j_i_base
 *  -32  : src_ip1j_i_base
 *  -40  : src_ij_i_base
 * ================================================================ */
.macro compute_step
    /* ---- i-loop initialization ---- */
    movq    $1, %rsi                /* i = 1 */
.L_i_loop:
    /* Load n, check i <= n-2  (i < n-1) */
    movq    -8(%rsp), %rax          /* n */
    leaq    -1(%rax), %rax          /* n-1 */
    cmpq    %rax, %rsi
    jge     .L_i_loop_end

    /* Compute i_stride = i * stride_i */
    movq    %rsi, %rax
    imulq   %rbp, %rax              /* rax = i_stride */

    /* Compute i-base pointers (no j offset yet) */
    /* src_ij_i = src_global + i_stride */
    movq    %r13, %r8
    addq    %rax, %r8
    /* src_ip1j_i = src_ij_i + stride_i */
    movq    %r8, %r9
    addq    %rbp, %r9
    /* src_im1j_i = src_ij_i - stride_i */
    movq    %r8, %r10
    subq    %rbp, %r10
    /* dst_ij_i = dst_global + i_stride */
    movq    %r14, %r12
    addq    %rax, %r12

    /* Save i-bases to stack for next j iteration */
    movq    %r8,  -40(%rsp)         /* src_ij_i_base */
    movq    %r9,  -32(%rsp)         /* src_ip1j_i_base */
    movq    %r10, -24(%rsp)         /* src_im1j_i_base */
    movq    %r12, -16(%rsp)         /* dst_ij_i_base */

    /* ---- j-loop ---- */
    movq    $1, %rdi                /* j = 1 */
.L_j_loop:
    /* Check j <= n-2 */
    movq    -8(%rsp), %rax          /* n */
    leaq    -1(%rax), %rax          /* n-1 */
    cmpq    %rax, %rdi
    jge     .L_j_loop_end

    /* Reload i-bases */
    movq    -40(%rsp), %r8          /* src_ij_i */
    movq    -32(%rsp), %r9          /* src_ip1j_i */
    movq    -24(%rsp), %r10         /* src_im1j_i */
    movq    -16(%rsp), %r12         /* dst_ij_i */

    /* Compute j_stride = j * stride_j */
    movq    %rdi, %rcx
    imulq   %r15, %rcx              /* rcx = j_stride */

    /* Build j-offset pointers (overwrite i-bases, use R11,RDX for j±1) */
    /* src_jp1j = src_ij_i + j_stride + stride_j */
    movq    %r8, %r11
    addq    %rcx, %r11
    addq    %r15, %r11
    /* src_jm1j = src_ij_i + j_stride - stride_j */
    movq    %r8, %rdx
    addq    %rcx, %rdx
    subq    %r15, %rdx
    /* src_ij_j = src_ij_i + j_stride */
    addq    %rcx, %r8
    /* src_ip1j_j = src_ip1j_i + j_stride */
    addq    %rcx, %r9
    /* src_im1j_j = src_im1j_i + j_stride */
    addq    %rcx, %r10
    /* dst_ij_j = dst_ij_i + j_stride */
    addq    %rcx, %r12

    /* ---- k-loop (vectorized) ---- */
    /* vec_count = (n-2)/4 */
    movq    -8(%rsp), %rax          /* n */
    subq    $2, %rax                /* n-2 */
    movq    %rax, %rcx              /* temporarily hold n-2 */
    shrq    $2, %rax                /* vec_count */
    testq   %rax, %rax
    jz      .L_k_remainder

    movq    $8, %rcx                /* k_offset = 8 (k=1) */
.L_k_vec_loop:
    /* Load 7 neighbor vectors + center */
    vmovupd (%r8, %rcx),    %ymm2   /* center */
    vmovupd 8(%r8, %rcx),   %ymm3   /* k+1 */
    vmovupd -8(%r8, %rcx),  %ymm4   /* k-1 */
    vmovupd (%r9, %rcx),    %ymm5   /* i+1 */
    vmovupd (%r10, %rcx),   %ymm6   /* i-1 */
    vmovupd (%r11, %rcx),   %ymm7   /* j+1 */
    vmovupd (%rdx, %rcx),   %ymm8   /* j-1 */

    /* sum_neighbors = (k+1+k-1) + (i+1+i-1) + (j+1+j-1) */
    vaddpd  %ymm3, %ymm4, %ymm9
    vaddpd  %ymm5, %ymm6, %ymm10
    vaddpd  %ymm7, %ymm8, %ymm11
    vaddpd  %ymm9, %ymm10, %ymm9
    vaddpd  %ymm9, %ymm11, %ymm9    /* ymm9 = sum_neighbors */

    /* result = 0.25*center + 0.125*sum_neighbors */
    vmulpd  %ymm0, %ymm9, %ymm9     /* 0.125 * sum_neighbors */
    vmulpd  %ymm1, %ymm2, %ymm10    /* 0.25  * center */
    vaddpd  %ymm9, %ymm10, %ymm9    /* ymm9 = result */

    /* Store */
    vmovupd %ymm9, (%r12, %rcx)

    addq    $32, %rcx               /* advance by 4 doubles (32 bytes) */
    decq    %rax
    jnz     .L_k_vec_loop

    /* ---- k-loop remainder (1..3 elements) ---- */
.L_k_remainder:
    movq    -8(%rsp), %rax          /* n */
    subq    $2, %rax                /* n-2 */
    andq    $3, %rax                /* rem = (n-2)%4 */
    testq   %rax, %rax
    jz      .L_j_next

    /* RCX currently holds next k_offset (byte offset) */
    movq    %rcx, %r9               /* save k_offset in r9 */
    xorq    %r10, %r10              /* rem_idx = 0 */
.L_rem_loop:
    /* Scalar loads via XMM (low 64 bits of YMM constants used) */
    vmovsd  (%r8, %r9),    %xmm2    /* center */
    vmovsd  8(%r8, %r9),   %xmm3    /* k+1 */
    vmovsd  -8(%r8, %r9),  %xmm4    /* k-1 */
    vmovsd  (%r9, %r9),    %xmm5    /* i+1 */
    vmovsd  (%r10, %r9),   %xmm6    /* i-1 */
    vmovsd  (%r11, %r9),   %xmm7    /* j+1 */
    vmovsd  (%rdx, %r9),   %xmm8    /* j-1 */

    vaddsd  %xmm3, %xmm4, %xmm9
    vaddsd  %xmm5, %xmm6, %xmm10
    vaddsd  %xmm7, %xmm8, %xmm11
    vaddsd  %xmm9, %xmm10, %xmm9
    vaddsd  %xmm9, %xmm11, %xmm9    /* sum_neighbors */

    vmulsd  %xmm0, %xmm9, %xmm9     /* 0.125 * sum */
    vmulsd  %xmm1, %xmm2, %xmm10    /* 0.25  * center */
    vaddsd  %xmm9, %xmm10, %xmm9    /* result */

    vmovsd  %xmm9, (%r12, %r9)      /* store */

    addq    $8, %r9                 /* next element */
    incq    %r10
    cmpq    %rax, %r10
    jl      .L_rem_loop

.L_j_next:
    incq    %rdi
    jmp     .L_j_loop

.L_j_loop_end:
    incq    %rsi
    jmp     .L_i_loop

.L_i_loop_end:
.endm

/* The macro is expanded at the two call sites above.
 * Since we used `call compute_step` placeholders, we need to replace them
 * with the actual macro expansion. In GAS, we can't call a macro.
 * So we write the macro body directly at the two sites.
 * For brevity in this answer, the macro definition above is for readability.
 * The actual code duplicates the macro body at the two labels.
 * Below is the complete file with macro expanded inline. */

/* --- Actual implementation with macro expanded --- */
/* The code above defines the macro but the calls `call compute_step` are invalid.
 * We must replace the two `call compute_step` lines with the macro body.
 * Due to the single code block requirement, the final code below has the
 * macro body inlined twice (marked STEP1 and STEP2). */

.section .text
.align 16
.globl heat3d
.type heat3d, @function

heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx
    movq    %rsi, %r12
    movq    %rdx, %r13
    movq    %rcx, %r14

    movq    %r12, -8(%rsp)

    movq    %r12, %rax
    shlq    $3, %rax
    movq    %rax, %r15
    imulq   %r12, %rax
    movq    %rax, %rbp

    vmovupd c_0_125(%rip), %ymm0
    vmovupd c_0_25(%rip),  %ymm1

.L_tstep_loop:
/* ---------- STEP 1: src=R13, dst=R14 ---------- */
    movq    $1, %rsi
.L_i_loop_1:
    movq    -8(%rsp), %rax
    leaq    -1(%rax), %rax
    cmpq    %rax, %rsi
    jge     .L_i_loop_end_1

    movq    %rsi, %rax
    imulq   %rbp, %rax

    movq    %r13, %r8
    addq    %rax, %r8
    movq    %r8, %r9
    addq    %rbp, %r9
    movq    %r8, %r10
    subq    %rbp, %r10
    movq    %r14, %r12
    addq    %rax, %r12

    movq    %r8,  -40(%rsp)
    movq    %r9,  -32(%rsp)
    movq    %r10, -24(%rsp)
    movq    %r12, -16(%rsp)

    movq    $1, %rdi
.L_j_loop_1:
    movq    -8(%rsp), %rax
    leaq    -1(%rax), %rax
    cmpq    %rax, %rdi
    jge     .L_j_loop_end_1

    movq    -40(%rsp), %r8
    movq    -32(%rsp), %r9
    movq    -24(%rsp), %r10
    movq    -16(%rsp), %r12

    movq    %rdi, %rcx
    imulq   %r15, %rcx

    movq    %r8, %r11
    addq    %rcx, %r11
    addq    %r15, %r11
    movq    %r8, %rdx
    addq    %rcx, %rdx
    subq    %r15, %rdx
    addq    %rcx, %r8
    addq    %rcx, %r9
    addq    %rcx, %r10
    addq    %rcx, %r12

    movq    -8(%rsp), %rax
    subq    $2, %rax
    movq    %rax, %rcx
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .L_k_remainder_1

    movq    $8, %rcx
.L_k_vec_loop_1:
    vmovupd (%r8, %rcx),    %ymm2
    vmovupd 8(%r8, %rcx),   %ymm3
    vmovupd -8(%r8, %rcx),  %ymm4
    vmovupd (%r9, %rcx),    %ymm5
    vmovupd (%r10, %rcx),   %ymm6
    vmovupd (%r11, %rcx),   %ymm7
    vmovupd (%rdx, %rcx),   %ymm8

    vaddpd  %ymm3, %ymm4, %ymm9
    vaddpd  %ymm5, %ymm6, %ymm10
    vaddpd  %ymm7, %ymm8, %ymm11
    vaddpd  %ymm9, %ymm10, %ymm9
    vaddpd  %ymm9, %ymm11, %ymm9
    vmulpd  %ymm0, %ymm9, %ymm9
    vmulpd  %ymm1, %ymm2, %ymm10
    vaddpd  %ymm9, %ymm10, %ymm9
    vmovupd %ymm9, (%r12, %rcx)

    addq    $32, %rcx
    decq    %rax
    jnz     .L_k_vec_loop_1

.L_k_remainder_1:
    movq    -8(%rsp), %rax
    subq    $2, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .L_j_next_1

    movq    %rcx, %r9
    xorq    %r10, %r10
.L_rem_loop_1:
    vmovsd  (%r8, %r9),    %xmm2
    vmovsd  8(%r8, %r9),   %xmm3
    vmovsd  -8(%r8, %r9),  %xmm4
    vmovsd  (%r9, %r9),    %xmm5
    vmovsd  (%r10, %r9),   %xmm6
    vmovsd  (%r11, %r9),   %xmm7
    vmovsd  (%rdx, %r9),   %xmm8

    vaddsd  %xmm3, %xmm4, %xmm9
    vaddsd  %xmm5, %xmm6, %xmm10
    vaddsd  %xmm7, %xmm8, %xmm11
    vaddsd  %xmm9, %xmm10, %xmm9
    vaddsd  %xmm9, %xmm11, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmulsd  %xmm1, %xmm2, %xmm10
    vaddsd  %xmm9, %xmm10, %xmm9
    vmovsd  %xmm9, (%r12, %r9)

    addq    $8, %r9
    incq    %r10
    cmpq    %rax, %r10
    jl      .L_rem_loop_1

.L_j_next_1:
    incq    %rdi
    jmp     .L_j_loop_1

.L_j_loop_end_1:
    incq    %rsi
    jmp     .L_i_loop_1

.L_i_loop_end_1:
/* Swap src/dst */
    movq    %r13, %rax
    movq    %r14, %r13
    movq    %rax, %r14

/* ---------- STEP 2: src=R13, dst=R14 (swapped) ---------- */
    movq    $1, %rsi
.L_i_loop_2:
    movq    -8(%rsp), %rax
    leaq    -1(%rax), %rax
    cmpq    %rax, %rsi
    jge     .L_i_loop_end_2

    movq    %rsi, %rax
    imulq   %rbp, %rax

    movq    %r13, %r8
    addq    %rax, %r8
    movq    %r8, %r9
    addq    %rbp, %r9
    movq    %r8, %r10
    subq    %rbp, %r10
    movq    %r14, %r12
    addq    %rax, %r12

    movq    %r8,  -40(%rsp)
    movq    %r9,  -32(%rsp)
    movq    %r10, -24(%rsp)
    movq    %r12, -16(%rsp)

    movq    $1, %rdi
.L_j_loop_2:
    movq    -8(%rsp), %rax
    leaq    -1(%rax), %rax
    cmpq    %rax, %rdi
    jge     .L_j_loop_end_2

    movq    -40(%rsp), %r8
    movq    -32(%rsp), %r9
    movq    -24(%rsp), %r10
    movq    -16(%rsp), %r12

    movq    %rdi, %rcx
    imulq   %r15, %rcx

    movq    %r8, %r11
    addq    %rcx, %r11
    addq    %r15, %r11
    movq    %r8, %rdx
    addq    %rcx, %rdx
    subq    %r15, %rdx
    addq    %rcx, %r8
    addq    %rcx, %r9
    addq    %rcx, %r10
    addq    %rcx, %r12

    movq    -8(%rsp), %rax
    subq    $2, %rax
    movq    %rax, %rcx
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .L_k_remainder_2

    movq    $8, %rcx
.L_k_vec_loop_2:
    vmovupd (%r8, %rcx),    %ymm2
    vmovupd 8(%r8, %rcx),   %ymm3
    vmovupd -8(%r8, %rcx),  %ymm4
    vmovupd (%r9, %rcx),    %ymm5
    vmovupd (%r10, %rcx),   %ymm6
    vmovupd (%r11, %rcx),   %ymm7
    vmovupd (%rdx, %rcx),   %ymm8

    vaddpd  %ymm3, %ymm4, %ymm9
    vaddpd  %ymm5, %ymm6, %ymm10
    vaddpd  %ymm7, %ymm8, %ymm11
    vaddpd  %ymm9, %ymm10, %ymm9
    vaddpd  %ymm9, %ymm11, %ymm9
    vmulpd  %ymm0, %ymm9, %ymm9
    vmulpd  %ymm1, %ymm2, %ymm10
    vaddpd  %ymm9, %ymm10, %ymm9
    vmovupd %ymm9, (%r12, %rcx)

    addq    $32, %rcx
    decq    %rax
    jnz     .L_k_vec_loop_2

.L_k_remainder_2:
    movq    -8(%rsp), %rax
    subq    $2, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .L_j_next_2

    movq    %rcx, %r9
    xorq    %r10, %r10
.L_rem_loop_2:
    vmovsd  (%r8, %r9),    %xmm2
    vmovsd  8(%r8, %r9),   %xmm3
    vmovsd  -8(%r8, %r9),  %xmm4
    vmovsd  (%r9, %r9),    %xmm5
    vmovsd  (%r10, %r9),   %xmm6
    vmovsd  (%r11, %r9),   %xmm7
    vmovsd  (%rdx, %r9),   %xmm8

    vaddsd  %xmm3, %xmm4, %xmm9
    vaddsd  %xmm5, %xmm6, %xmm10
    vaddsd  %xmm7, %xmm8, %xmm11
    vaddsd  %xmm9, %xmm10, %xmm9
    vaddsd  %xmm9, %xmm11, %xmm9
    vmulsd  %xmm0, %xmm9, %xmm9
    vmulsd  %xmm1, %xmm2, %xmm10
    vaddsd  %xmm9, %xmm10, %xmm9
    vmovsd  %xmm9, (%r12, %r9)

    addq    $8, %r9
    incq    %r10
    cmpq    %rax, %r10
    jl      .L_rem_loop_2

.L_j_next_2:
    incq    %rdi
    jmp     .L_j_loop_2

.L_j_loop_end_2:
    incq    %rsi
    jmp     .L_i_loop_2

.L_i_loop_end_2:
/* Swap back */
    movq    %r13, %rax
    movq    %r14, %r13
    movq    %rax, %r14

    decq    %rbx
    jnz     .L_tstep_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size heat3d, .-heat3d
