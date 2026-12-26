#include <sys/asm.h>

/*
 * void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B, const double *C,
 *          double *D)
 *
 * System V AMD64 ABI register mapping:
 *   rdi  = ni
 *   rsi  = nj
 *   rdx  = nk
 *   rcx  = nl
 *   xmm0 = alpha
 *   xmm1 = beta
 *   r8   = tmp   (ni x nj)
 *   r9   = A     (ni x nk)
 *  [rsp+8]  = B   (nk x nj)
 *  [rsp+16] = C   (nj x nl)
 *  [rsp+24] = D   (ni x nl)
 *
 * Row-major layout: element (i, j) of a matrix with C columns at i*C + j.
 */

.section .rodata
.align 32
alpha_broadcast: .double 0.0, 0.0       /* placeholder – will be overwritten */

.section .text
.align 16
.global mm2
.type   mm2, @function

mm2:
    /* ------------------------------------------------------------------ *
     * Prologue – save callee-saved registers we will clobber              *
     * ------------------------------------------------------------------ */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    /* ------------------------------------------------------------------ *
     * Copy scalar arguments to stable registers                           *
     * ------------------------------------------------------------------ */
    movq    %rdi, %r12        /* ni */
    movq    %rsi, %r13        /* nj */
    movq    %rdx, %r14        /* nk */
    movq    %rcx, %r15        /* nl */

    /* xmm0 = alpha, xmm1 = beta – keep in xmm6 / xmm7 */
    vmovapd %xmm0, %xmm6
    vmovapd %xmm1, %xmm7

    /* Pointers */
    movq    %r8,  %r8         /* tmp  (already in r8) */
    movq    %r9,  %r9         /* A    (already in r9) */
    movq    8(%rbp),  %r10    /* B */
    movq    16(%rbp), %r11    /* C */
    movq    24(%rbp), %rax    /* D */

    /* ------------------------------------------------------------------ *
     * Broadcast alpha to a YMM register (4 doubles)                        *
     * ------------------------------------------------------------------ */
    vbroadcastsd %xmm6, %ymm6          /* ymm6 = [alpha, alpha, alpha, alpha] */

    /* =================================================================== *
     *  PHASE 1:  tmp = alpha * A * B     (ni x nj)                         *
     *           tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]                *
     *           We compute 4 columns of B at a time (AVX2, 256-bit).       *
     * =================================================================== */

    /* Outer loop over i (rows of A / rows of tmp) */
    xorq    %rbx, %rbx                /* i = 0 */
.L_outer_i:
    cmpq    %r12, %rbx
    jge     .L_phase1_done

    /* --------------------------------------------------------------- *
     * Pointer to current row of A (length nk)                          *
     * --------------------------------------------------------------- */
    leaq    (%r9,%rbx,8), %rdx        /* A + i*nk  (r9 = A, rbx = i) */
    imulq   %r14, %rdx                /* rdx = A + i*nk (byte offset)  */
    addq    %r9, %rdx                 /* rdx = &A[i][0]                */

    /* --------------------------------------------------------------- *
     * Inner loop over k (columns of A / rows of B)                     *
     * --------------------------------------------------------------- */
    xorq    %rcx, %rcx                /* k = 0 */
.L_loop_k:
    cmpq    %r14, %rcx
    jge     .L_k_done

    /* Load A[i][k] and broadcast to ymm0 */
    vmovsd  (%rdx,%rcx,8), %xmm0      /* scalar A[i][k] */
    vbroadcastsd %xmm0, %ymm0         /* ymm0 = [Aik, Aik, Aik, Aik] */

    /* Multiply by alpha -> ymm0 = alpha * A[i][k] */
    vmulpd  %ymm6, %ymm0, %ymm0       /* ymm0 *= alpha */

    /* Pointer to B[k][0] (row k of B, length nj) */
    leaq    (%r10,%rcx,8), %rsi       /* B + k*nj */
    imulq   %r13, %rsi                /* rsi = B + k*nj (bytes) */
    addq    %r10, %rsi                /* rsi = &B[k][0] */

    /* Pointer to tmp[i][0] (row i of tmp, length nj) */
    leaq    (%r8,%rbx,8), %rdi        /* tmp + i*nj */
    imulq   %r13, %rdi                /* rdi = tmp + i*nj (bytes) */
    addq    %r8, %rdi                 /* rdi = &tmp[i][0] */

    /* ----------------------------------------------------------- *
     * Vector loop over j (columns of B / columns of tmp), step 4   *
     * ----------------------------------------------------------- */
    xorq    %rax, %rax                /* j = 0 */
.L_loop_j_vec:
    leaq    (%rax,%rax,4), %rdx       /* j*4 (avoid shift) */
    cmpq    %r13, %rdx
    jge     .L_j_vec_done

    /* Load 4 doubles from B[k][j..j+3] */
    vmovupd (%rsi,%rax,8), %ymm1      /* ymm1 = B[k][j:j+3] */

    /* Load current tmp[i][j..j+3] */
    vmovupd (%rdi,%rax,8), %ymm2      /* ymm2 = tmp[i][j:j+3] */

    /* FMA: tmp += alpha*Aik * Bkj  ->  ymm2 = ymm2 + ymm0*ymm1 */
    vfmadd231pd %ymm1, %ymm0, %ymm2   /* ymm2 = ymm2 + ymm0*ymm1 */

    /* Store back */
    vmovupd %ymm2, (%rdi,%rax,8)

    addq    $4, %rax
    jmp     .L_loop_j_vec
.L_j_vec_done:

    /* ----------------------------------------------------------- *
     * Remainder loop (j not multiple of 4)                         *
     * ----------------------------------------------------------- */
    movq    %rax, %rdx                /* j_start */
.L_loop_j_scalar:
    cmpq    %r13, %rdx
    jge     .L_j_scalar_done

    /* tmp[i][j] += alpha * A[i][k] * B[k][j] */
    vmovsd  (%rsi,%rdx,8), %xmm1      /* B[k][j] */
    vmulsd  %xmm0, %xmm1, %xmm1       /* alpha*Aik * Bkj */
    vmovsd  (%rdi,%rdx,8), %xmm2      /* tmp[i][j] */
    vaddsd  %xmm1, %xmm2, %xmm2       /* accumulate */
    vmovsd  %xmm2, (%rdi,%rdx,8)      /* store */

    incq    %rdx
    jmp     .L_loop_j_scalar
.L_j_scalar_done:

    incq    %rcx                      /* k++ */
    jmp     .L_loop_k
.L_k_done:

    incq    %rbx                      /* i++ */
    jmp     .L_outer_i
.L_phase1_done:

    /* =================================================================== *
     *  PHASE 2:  D = beta*D + tmp * C    (ni x nl)                         *
     *           D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]        *
     *           We compute 4 columns of C at a time.                       *
     * =================================================================== */

    /* Broadcast beta */
    vbroadcastsd %xmm7, %ymm7          /* ymm7 = [beta, beta, beta, beta] */

    xorq    %rbx, %rbx                /* i = 0 */
.L_outer_i2:
    cmpq    %r12, %rbx
    jge     .L_phase2_done

    /* Scale D[i][:] by beta (vectorised by 4) */
    leaq    (%rax,%rbx,8), %rdi       /* D + i*nl */
    imulq   %r15, %rdi                /* rdi = D + i*nl (bytes) */
    addq    %rax, %rdi                /* rdi = &D[i][0] */

    xorq    %rcx, %rcx                /* j = 0 */
.L_scale_vec:
    leaq    (%rcx,%rcx,4), %rdx
    cmpq    %r15, %rdx
    jge     .L_scale_vec_done

    vmovupd (%rdi,%rcx,8), %ymm0      /* load 4 D[i][j] */
    vmulpd  %ymm7, %ymm0, %ymm0       /* *= beta */
    vmovupd %ymm0, (%rdi,%rcx,8)      /* store */
    addq    $4, %rcx
    jmp     .L_scale_vec
.L_scale_vec_done:
    /* scalar remainder for beta scaling */
    movq    %rcx, %rdx
.L_scale_scalar:
    cmpq    %r15, %rdx
    jge     .L_scale_scalar_done
    vmovsd  (%rdi,%rdx,8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rdx,8)
    incq    %rdx
    jmp     .L_scale_scalar
.L_scale_scalar_done:

    /* ----------------------------------------------------------- *
     * Accumulate tmp[i][:] * C[:,:] into D[i][:]                   *
     * ----------------------------------------------------------- */
    /* Pointer to tmp[i][0] */
    leaq    (%r8,%rbx,8), %rsi        /* tmp + i*nj */
    imulq   %r13, %rsi                /* rsi = tmp + i*nj (bytes) */
    addq    %r8, %rsi                 /* rsi = &tmp[i][0] */

    xorq    %rcx, %rcx                /* k = 0 (index over nj) */
.L_loop_k2:
    cmpq    %r13, %rcx
    jge     .L_k2_done

    /* Broadcast tmp[i][k] */
    vmovsd  (%rsi,%rcx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0         /* ymm0 = [tmp_ik, tmp_ik, tmp_ik, tmp_ik] */

    /* Pointer to C[k][0] */
    leaq    (%r11,%rcx,8), %rdx       /* C + k*nl */
    imulq   %r15, %rdx                /* rdx = C + k*nl (bytes) */
    addq    %r11, %rdx                /* rdx = &C[k][0] */

    /* Vector loop over j (columns of C / D), step 4 */
    xorq    %rax, %rax                /* j = 0 */
.L_loop_j2_vec:
    leaq    (%rax,%rax,4), %rdi
    cmpq    %r15, %rdi
    jge     .L_j2_vec_done

    vmovupd (%rdx,%rax,8), %ymm1      /* C[k][j:j+3] */
    vmovupd (%rdi,%rax,8), %ymm2      /* D[i][j:j+3] (current) */
    vfmadd231pd %ymm1, %ymm0, %ymm2   /* D += tmp_ik * Ckj */
    vmovupd %ymm2, (%rdi,%rax,8)

    addq    $4, %rax
    jmp     .L_loop_j2_vec
.L_j2_vec_done:

    /* Scalar remainder for j */
    movq    %rax, %rdi
.L_loop_j2_scalar:
    cmpq    %r15, %rdi
    jge     .L_j2_scalar_done

    vmovsd  (%rdx,%rdi,8), %xmm1      /* C[k][j] */
    vmovsd  (%rdi,%rdi,8), %xmm2      /* D[i][j] */
    vfmadd231sd %xmm1, %xmm0, %xmm2   /* D += tmp_ik * Ckj */
    vmovsd  %xmm2, (%rdi,%rdi,8)

    incq    %rdi
    jmp     .L_loop_j2_scalar
.L_j2_scalar_done:

    incq    %rcx                      /* k++ */
    jmp     .L_loop_k2
.L_k2_done:

    incq    %rbx                      /* i++ */
    jmp     .L_outer_i2
.L_phase2_done:

    /* ------------------------------------------------------------------ *
     * Epilogue                                                             *
     * ------------------------------------------------------------------ */
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2

