/*  mm3.s  –  AVX2 implementation of the three matrix multiplications
 *  void mm3(long ni, long nj, long nk, long nl, long nm,
 *           double *E, const double *A, const double *B,
 *           double *F, const double *C, const double *D, double *G);
 *
 *  All matrices are stored row-major.  G is the only output; E and F
 *  may be used as scratch space.
 */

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

        /* Stack arguments (after return address, 6 saved regs, and 8-byte padding) */
        /*  rsp+64  = A   (7th arg)   */
        /*  rsp+72  = B   (8th arg)   */
        /*  rsp+80  = F   (9th arg)   */
        /*  rsp+88  = C   (10th arg)  */
        /*  rsp+96  = D   (11th arg)  */
        /*  rsp+104 = G   (12th arg)  */

/* ===================================================================
 *  Kernel 1:  E = A * B          (ni x nk) * (nk x nj)  ->  (ni x nj)
 * =================================================================== */
        movq    64(%rsp), %rsi        /* A */
        movq    72(%rsp), %rdi        /* B */

        movq    %r15, %r11            /* r11 = E_row_ptr */
        movq    %rbx, %r10            /* r10 = outer loop counter (ni) */

        /* nj_vector = nj / 4 */
        movq    %rbp, %rdx
        shrq    $2, %rdx              /* rdx = nj_vector */

.align 16
kernel1_outer:
        /* Zero the result row (E_row) */
        testq   %rdx, %rdx
        jz      kernel1_zero_scalar_setup
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r11, %r8             /* r8 = E_ptr */
        movq    %rdx, %r9             /* r9 = inner loop counter */
kernel1_zero_vec:
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
        decq    %r9
        jnz     kernel1_zero_vec
        jmp     kernel1_zero_scalar_loop

kernel1_zero_scalar_setup:
        movq    %r11, %r8             /* start at row beginning if vector loop skipped */

kernel1_zero_scalar_loop:
        movq    %rbp, %r9
        andq    $3, %r9
        jz      kernel1_k_loop
        vxorpd  %xmm0, %xmm0, %xmm0
kernel1_zero_sca:
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        decq    %r9
        jnz     kernel1_zero_sca

kernel1_k_loop:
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
        jz      kernel1_k_scalar_setup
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
        jmp     kernel1_k_scalar_loop

kernel1_k_scalar_setup:
        movq    %r11, %r8             /* reset E_ptr if vector loop skipped */

kernel1_k_scalar_loop:
        /* Remainder columns (nj % 4) */
        movq    %rbp, %r9
        andq    $3, %r9
        jz      kernel1_k_next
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

        /* Advance to next row of E only (A pointer already at next row) */
        leaq    (%r11,%rbp,8), %r11   /* E_row += nj*8 */
        decq    %r10
        jnz     kernel1_outer

/* ===================================================================
 *  Kernel 2:  F = C * D          (nj x nm) * (nm x nl)  ->  (nj x nl)
 * =================================================================== */
        movq    88(%rsp), %rsi        /* C */
        movq    96(%rsp), %rdi        /* D */
        movq    80(%rsp), %r11        /* F */

        movq    %rbp, %r10            /* outer loop counter = nj */
        movq    %r13, %rdx
        shrq    $2, %rdx              /* rdx = nl_vector */

.align 16
kernel2_outer:
        /* Zero F row */
        testq   %rdx, %rdx
        jz      kernel2_zero_scalar_setup
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r11, %r8
        movq    %rdx, %r9
kernel2_zero_vec:
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
        decq    %r9
        jnz     kernel2_zero_vec
        jmp     kernel2_zero_scalar_loop

kernel2_zero_scalar_setup:
        movq    %r11, %r8

kernel2_zero_scalar_loop:
        movq    %r13, %r9
        andq    $3, %r9
        jz      kernel2_k_loop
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
        jz      kernel2_k_scalar_setup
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
        jmp     kernel2_k_scalar_loop

kernel2_k_scalar_setup:
        movq    %r11, %r8

kernel2_k_scalar_loop:
        movq    %r13, %r9
        andq    $3, %r9
        jz      kernel2_k_next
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

        /* Advance to next row of F only (C pointer already at next row) */
        leaq    (%r11,%r13,8), %r11   /* F_row += nl*8 */
        decq    %r10
        jnz     kernel2_outer

/* ===================================================================
 *  Kernel 3:  G = E * F          (ni x nj) * (nj x nl)  ->  (ni x nl)
 * =================================================================== */
        movq    %r15, %rsi            /* E base */
        movq    80(%rsp), %rdi        /* F base */
        movq    104(%rsp), %r11       /* G base */

        movq    %rbx, %r10            /* outer loop counter = ni */
        movq    %r13, %rdx
        shrq    $2, %rdx              /* rdx = nl_vector */

.align 16
kernel3_outer:
        /* Zero G row */
        testq   %rdx, %rdx
        jz      kernel3_zero_scalar_setup
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r11, %r8
        movq    %rdx, %r9
kernel3_zero_vec:
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
        decq    %r9
        jnz     kernel3_zero_vec
        jmp     kernel3_zero_scalar_loop

kernel3_zero_scalar_setup:
        movq    %r11, %r8

kernel3_zero_scalar_loop:
        movq    %r13, %r9
        andq    $3, %r9
        jz      kernel3_k_loop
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
        jz      kernel3_k_scalar_setup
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
        jmp     kernel3_k_scalar_loop

kernel3_k_scalar_setup:
        movq    %r11, %r8

kernel3_k_scalar_loop:
        movq    %r13, %r9
        andq    $3, %r9
        jz      kernel3_k_next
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

        /* Advance to next row of G only (E pointer already at next row) */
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
