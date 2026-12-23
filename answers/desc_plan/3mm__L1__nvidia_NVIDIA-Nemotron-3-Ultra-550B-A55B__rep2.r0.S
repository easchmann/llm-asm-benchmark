/*  mm3.s  –  AVX2 implementation of the three matrix multiplications
 *  void mm3(long ni, long nj, long nk, long nl, long nm,
 *           double *E, const double *A, const double *B,
 *           double *F, const double *C, const double *D, double *G);
 *
 *  All matrices are stored row-major.  G is the only output; E and F
 *  may be used as scratch space.
 */

#include <stddef.h>

.text
.globl  mm3
.type   mm3,@function
.align  32
mm3:
/* -------------------------------------------------------------
 *  Prologue: save callee-saved registers, copy arguments
 * ------------------------------------------------------------ */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp                /* keep 16-byte stack alignment */

        movq    %rdi, %rbx              /* rbx = ni  */
        movq    %rsi, %rbp              /* rbp = nj  */
        movq    %rdx, %r12              /* r12 = nk  */
        movq    %rcx, %r13              /* r13 = nl  */
        movq    %r8,  %r14              /* r14 = nm  */
        movq    %r9,  %r15              /* r15 = E   */

        /* Stack arguments (after return address and 6 saved registers) */
        /*  [rsp+8]  = A   (7th arg)   */
        /*  [rsp+16] = B   (8th arg)   */
        /*  [rsp+24] = F   (9th arg)   */
        /*  [rsp+32] = C   (10th arg)  */
        /*  [rsp+40] = D   (11th arg)  */
        /*  [rsp+48] = G   (12th arg)  */

        /* We will load these when needed in each kernel. */

/* ===================================================================
 *  Kernel 1:  E = A * B          (ni x nk) * (nk x nj)  ->  (ni x nj)
 * =================================================================== */
        /* r15 = E base */
        movq    56(%rsp), %rsi        /* A */
        movq    64(%rsp), %rdi        /* B */

        /* rsi = current row of A, r11 = current row of E */
        movq    %rsi, %r11            /* r11 = E_row_ptr = E */
        movq    %rbx, %r10            /* r10 = outer loop counter (ni) */

        /* nj_vector = nj / 4 */
        movq    %rbp, %rdx
        shrq    $2, %rdx              /* rdx = nj_vector */

.align 16
kernel1_outer:
        /* Zero the result row (E_row) */
        testq   %rdx, %rdx
        jz      kernel1_scalar_init
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r11, %r8             /* r8 = E_ptr */
        movq    %rdx, %r9             /* r9 = inner loop counter */
kernel1_zero_vec:
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
        decq    %r9
        jnz     kernel1_zero_vec
kernel1_scalar_init:
        movq    %rbp, %r9
        andq    $3, %r9
        jz      kernel1_k_loop
        movq    %r11, %r8
        vxorpd  %xmm0, %xmm0, %xmm0
kernel1_zero_sca:
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        decq    %r9
        jnz     kernel1_zero_sca

kernel1_k_loop:
        /* rcx = k index (0 .. nk-1) */
        xorq    %rcx, %rcx
.align 16
kernel1_k_outer:
        /* Broadcast A[i,k] */
        vbroadcastsd (%rsi), %ymm0

        /* B_row_ptr = B + k * nj * 8 */
        movq    %rcx, %rax
        imulq   %rbp, %rax            /* rax = k * nj */
        shlq    $3, %rax              /* *8 */
        addq    %rdi, %rax            /* rax = B + k*nj*8 */

        /* Vector loop over nj */
        testq   %rdx, %rdx
        jz      kernel1_k_scalar
        movq    %r11, %r8             /* r8 = E_ptr */
        movq    %rdx, %r9
kernel1_k_vec:
        vmovupd (%rax), %ymm1         /* load B[k, j:j+3] */
        vmovupd (%r8), %ymm2          /* load E[i, j:j+3] */
        vmulpd  %ymm1, %ymm0, %ymm1   /* A[i,k] * B[k, j:j+3] */
        vaddpd  %ymm2, %ymm1, %ymm1   /* + E[i, j:j+3] */
        vmovupd %ymm1, (%r8)          /* store */
        addq    $32, %rax
        addq    $32, %r8
        decq    %r9
        jnz     kernel1_k_vec

kernel1_k_scalar:
        /* Remainder columns (nj % 4) */
        movq    %rbp, %r9
        andq    $3, %r9
        jz      kernel1_k_next
        movq    %r11, %r8
kernel1_k_sca:
        vmovsd  (%rax), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r8)
        addq    $8, %rax
        addq    $8, %r8
        decq    %r9
        jnz     kernel1_k_sca

kernel1_k_next:
        incq    %rcx
        addq    $8, %rsi              /* advance A row pointer by 1 element (8 bytes) */
        cmpq    %r12, %rcx
        jne     kernel1_k_outer

        /* Advance to next row of A and E */
        leaq    (%rsi,%r12,8), %rsi   /* A_row += nk*8 */
        leaq    (%r11,%rbp,8), %r11   /* E_row += nj*8 */
        decq    %r10
        jnz     kernel1_outer

/* ===================================================================
 *  Kernel 2:  F = C * D          (nj x nm) * (nm x nl)  ->  (nj x nl)
 * =================================================================== */
        movq    88(%rsp), %rsi        /* C */
        movq    96(%rsp), %rdi        /* D */
        movq    72(%rsp), %r11        /* F */

        movq    %rbp, %r10            /* outer loop counter = nj */
        movq    %r13, %rdx
        shrq    $2, %rdx              /* rdx = nl_vector */

.align 16
kernel2_outer:
        /* Zero F row */
        testq   %rdx, %rdx
        jz      kernel2_scalar_init
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r11, %r8
        movq    %rdx, %r9
kernel2_zero_vec:
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
        decq    %r9
        jnz     kernel2_zero_vec
kernel2_scalar_init:
        movq    %r13, %r9
        andq    $3, %r9
        jz      kernel2_k_loop
        movq    %r11, %r8
        vxorpd  %xmm0, %xmm0, %xmm0
kernel2_zero_sca:
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        decq    %r9
        jnz     kernel2_zero_sca

kernel2_k_loop:
        xorq    %rcx, %rcx
.align 16
kernel2_k_outer:
        vbroadcastsd (%rsi), %ymm0

        /* D_row_ptr = D + k * nl * 8 */
        movq    %rcx, %rax
        imulq   %r13, %rax
        shlq    $3, %rax
        addq    %rdi, %rax

        testq   %rdx, %rdx
        jz      kernel2_k_scalar
        movq    %r11, %r8
        movq    %rdx, %r9
kernel2_k_vec:
        vmovupd (%rax), %ymm1
        vmovupd (%r8), %ymm2
        vmulpd  %ymm1, %ymm0, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%r8)
        addq    $32, %rax
        addq    $32, %r8
        decq    %r9
        jnz     kernel2_k_vec

kernel2_k_scalar:
        movq    %r13, %r9
        andq    $3, %r9
        jz      kernel2_k_next
        movq    %r11, %r8
kernel2_k_sca:
        vmovsd  (%rax), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r8)
        addq    $8, %rax
        addq    $8, %r8
        decq    %r9
        jnz     kernel2_k_sca

kernel2_k_next:
        incq    %rcx
        addq    $8, %rsi              /* advance C row pointer by 1 element */
        cmpq    %r14, %rcx
        jne     kernel2_k_outer

        leaq    (%rsi,%r14,8), %rsi   /* C_row += nm*8 */
        leaq    (%r11,%r13,8), %r11   /* F_row += nl*8 */
        decq    %r10
        jnz     kernel2_outer

/* ===================================================================
 *  Kernel 3:  G = E * F          (ni x nj) * (nj x nl)  ->  (ni x nl)
 * =================================================================== */
        movq    %r15, %rsi            /* E base */
        movq    72(%rsp), %rdi        /* F base */
        movq    104(%rsp), %r11       /* G base */

        movq    %rbx, %r10            /* outer loop counter = ni */
        movq    %r13, %rdx
        shrq    $2, %rdx              /* rdx = nl_vector */

.align 16
kernel3_outer:
        /* Zero G row */
        testq   %rdx, %rdx
        jz      kernel3_scalar_init
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r11, %r8
        movq    %rdx, %r9
kernel3_zero_vec:
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
        decq    %r9
        jnz     kernel3_zero_vec
kernel3_scalar_init:
        movq    %r13, %r9
        andq    $3, %r9
        jz      kernel3_k_loop
        movq    %r11, %r8
        vxorpd  %xmm0, %xmm0, %xmm0
kernel3_zero_sca:
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        decq    %r9
        jnz     kernel3_zero_sca

kernel3_k_loop:
        xorq    %rcx, %rcx
.align 16
kernel3_k_outer:
        vbroadcastsd (%rsi), %ymm0

        /* F_row_ptr = F + k * nl * 8 */
        movq    %rcx, %rax
        imulq   %r13, %rax
        shlq    $3, %rax
        addq    %rdi, %rax

        testq   %rdx, %rdx
        jz      kernel3_k_scalar
        movq    %r11, %r8
        movq    %rdx, %r9
kernel3_k_vec:
        vmovupd (%rax), %ymm1
        vmovupd (%r8), %ymm2
        vmulpd  %ymm1, %ymm0, %ymm1
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%r8)
        addq    $32, %rax
        addq    $32, %r8
        decq    %r9
        jnz     kernel3_k_vec

kernel3_k_scalar:
        movq    %r13, %r9
        andq    $3, %r9
        jz      kernel3_k_next
        movq    %r11, %r8
kernel3_k_sca:
        vmovsd  (%rax), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%r8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r8)
        addq    $8, %rax
        addq    $8, %r8
        decq    %r9
        jnz     kernel3_k_sca

kernel3_k_next:
        incq    %rcx
        addq    $8, %rsi              /* advance E row pointer by 1 element */
        cmpq    %rbp, %rcx
        jne     kernel3_k_outer

        leaq    (%rsi,%rbp,8), %rsi   /* E_row += nj*8 */
        leaq    (%r11,%r13,8), %r11   /* G_row += nl*8 */
        decq    %r10
        jnz     kernel3_outer

/* -------------------------------------------------------------
 *  Epilogue
 * ------------------------------------------------------------ */
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

.size   mm3, .-mm3
