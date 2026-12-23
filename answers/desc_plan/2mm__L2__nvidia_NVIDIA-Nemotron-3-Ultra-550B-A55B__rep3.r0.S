/*  mm2.S  —  x86‑64 AVX2 implementation of
 *  void mm2(long ni, long nj, long nk, long nl,
 *           double alpha, double beta,
 *           double *tmp, const double *A, const double *B,
 *           const double *C, double *D);
 *
 *  Computes  D = alpha*A*B*C + beta*D   with  tmp = alpha*A*B  (ni×nj).
 *  All matrices row‑major.  GNU as, AT&T syntax, System V ABI.
 */

#include <asm/asm.h>          /* for ENTRY/END macros if available */

.text
.global mm2
.type   mm2, @function
mm2:
/* -------------------------------------------------------------
 *  Prologue – save callee‑saved registers, grab stack arguments
 * ----------------------------------------------------------- */
    /* Stack arguments (before any pushes) */
    movq    8(%rsp),  %r10        /* B  */
    movq    16(%rsp), %r11        /* C  */
    movq    24(%rsp), %rbx        /* D  */

    pushq   %rbx                  /* save D base */
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Register arguments → callee‑saved */
    movq    %rdi, %r12            /* ni */
    movq    %rsi, %r13            /* nj */
    movq    %rdx, %r14            /* nk */
    movq    %rcx, %r15            /* nl */
    movsd   %xmm0, %xmm2          /* alpha */
    movsd   %xmm1, %xmm3          /* beta  */

    /* Base pointers already in registers:
     *   %r8  = tmp,  %r9 = A,  %r10 = B,  %r11 = C,  %rbx = D
     */

    /* Strides (bytes) */
    movq    %r14, %rbp;  salq $3, %rbp        /* stride_A = nk*8 */
    movq    %r13, %rdi;  salq $3, %rdi        /* stride_B = nj*8  (also stride_tmp) */
    movq    %r15, %rsi;  salq $3, %rsi        /* stride_C = nl*8  (also stride_D) */

/* =============================================================
 *  Phase 1 :  tmp = alpha * A * B        (ni × nj)
 *  Loops:  i = 0..ni-1,  k = 0..nk-1,  j = 0..nj-1 (vec 4)
 * =========================================================== */
    xorq    %rcx, %rcx            /* i = 0 */
    movq    %r8,  %rdx            /* tmp_row = tmp */
    movq    %r9,  %rax            /* A_row   = A */

.L_p1_outer:
    cmpq    %r12, %rcx
    jge     .L_p1_done

    /* ---- zero tmp[row] (nj elements) ---- */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r13, %r11            /* nj */
    shrq    $2, %r11
    testq   %r11, %r11
    jz      .L_p1_zero_scalar
    movq    %rdx, %r8             /* tmp_ptr */
.L_p1_zero_vec:
    vmovupd %ymm0, (%r8)
    addq    $32, %r8
    decq    %r11
    jnz     .L_p1_zero_vec
.L_p1_zero_scalar:
    movq    %r13, %r11
    andq    $3, %r11
    testq   %r11, %r11
    jz      .L_p1_zero_done
    movq    %rdx, %r8
.L_p1_zero_scloop:
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %r11
    jnz     .L_p1_zero_scloop
.L_p1_zero_done:

    /* ---- k‑loop ---- */
    xorq    %rsi, %rsi            /* k = 0 */
    movq    %r10, %r11            /* B_row = B */
.L_p1_kloop:
    cmpq    %r14, %rsi
    jge     .L_p1_kdone

    /* a = alpha * A[i,k]  → broadcast to YMM4 */
    movsd   (%rax,%rsi,8), %xmm4
    mulsd   %xmm2, %xmm4
    vbroadcastsd %xmm4, %ymm4

    /* vector j‑loop (4 doubles) */
    movq    %r13, %r12            /* vec_cnt = nj/4 */
    shrq    $2, %r12
    testq   %r12, %r12
    jz      .L_p1_scalar_j
    movq    %rdx, %r8             /* tmp_ptr = tmp_row */
    movq    %r11, %r9             /* B_ptr   = B_row   */
.L_p1_vec_j:
    vmovupd (%r9), %ymm0          /* load B */
    vmovupd (%r8), %ymm1          /* load tmp */
    vmulpd  %ymm4, %ymm0, %ymm0   /* alpha*Aik * B */
    vaddpd  %ymm1, %ymm0, %ymm0   /* + tmp */
    vmovupd %ymm0, (%r8)          /* store tmp */
    addq    $32, %r8
    addq    $32, %r9
    decq    %r12
    jnz     .L_p1_vec_j

    /* scalar j‑tail (nj%4) */
.L_p1_scalar_j:
    movq    %r13, %r12
    andq    $3, %r12
    testq   %r12, %r12
    jz      .L_p1_knext
    movq    %rdx, %r8
    movq    %r11, %r9
.L_p1_scalar_jloop:
    movsd   (%r9), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   (%r8), %xmm0
    movsd   %xmm0, (%r8)
    addq    $8, %r8
    addq    $8, %r9
    decq    %r12
    jnz     .L_p1_scalar_jloop

.L_p1_knext:
    incq    %rsi
    addq    %rdi, %r11            /* B_row += stride_B */
    jmp     .L_p1_kloop
.L_p1_kdone:

    /* advance to next row */
    addq    %rdi, %rdx            /* tmp_row += stride_tmp */
    addq    %rbp, %rax            /* A_row   += stride_A  */
    incq    %rcx
    jmp     .L_p1_outer
.L_p1_done:

/* =============================================================
 *  Phase 2 :  D = beta * D              (ni × nl)
 *  Loops:  i = 0..ni-1,  l = 0..nl-1 (vec 4)
 * =========================================================== */
    /* stride_D = nl*8  (already in %rsi from Phase‑1 setup) */
    vbroadcastsd %xmm3, %ymm3     /* broadcast beta */

    xorq    %rcx, %rcx            /* i = 0 */
    movq    %rbx, %rax            /* D_row = D */
.L_p2_outer:
    cmpq    %r12, %rcx
    jge     .L_p2_done

    /* vector l‑loop */
    movq    %r15, %r11            /* vec_cnt = nl/4 */
    shrq    $2, %r11
    testq   %r11, %r11
    jz      .L_p2_scalar
    movq    %rax, %r10            /* D_ptr */
.L_p2_vec:
    vmovupd (%r10), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r10)
    addq    $32, %r10
    decq    %r11
    jnz     .L_p2_vec

    /* scalar l‑tail */
.L_p2_scalar:
    movq    %r15, %r11
    andq    $3, %r11
    testq   %r11, %r11
    jz      .L_p2_next_row
    movq    %rax, %r10
.L_p2_scloop:
    movsd   (%r10), %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, (%r10)
    addq    $8, %r10
    decq    %r11
    jnz     .L_p2_scloop

.L_p2_next_row:
    addq    %rsi, %rax            /* D_row += stride_D */
    incq    %rcx
    jmp     .L_p2_outer
.L_p2_done:

/* =============================================================
 *  Phase 3 :  D += tmp * C              (ni × nl)
 *  Loops:  i = 0..ni-1,  j = 0..nj-1,  l = 0..nl-1 (vec 4)
 * =========================================================== */
    /* Preserve C base (was in %r11) into %r14 (nk dead after Phase‑1) */
    movq    %r11, %r14            /* C_base */
    /* stride_C = nl*8  → %r11 */
    movq    %r15, %r11;  salq $3, %r11

    movq    %r8,  %rax            /* tmp_row = tmp */
    movq    %rbx, %rdx            /* D_row   = D */
    xorq    %rcx, %rcx            /* i = 0 */
.L_p3_outer:
    cmpq    %r12, %rcx
    jge     .L_p3_done

    xorq    %rsi, %rsi            /* j = 0 */
    movq    %r14, %r10            /* C_row = C_base */
.L_p3_jloop:
    cmpq    %r13, %rsi
    jge     .L_p3_jdone

    /* t = tmp[i,j] → broadcast YMM4 */
    movsd   (%rax,%rsi,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    /* vector l‑loop */
    movq    %r15, %r9             /* vec_cnt = nl/4 */
    shrq    $2, %r9
    testq   %r9, %r9
    jz      .L_p3_scalar_l
    movq    %r10, %r8             /* C_ptr */
    movq    %rdx, %r11            /* D_ptr (scratch, stride_C in %r11! rename) */
    /* %r11 holds stride_C, so use %r10 for C_ptr, %rdx for D_row, need scratch for D_ptr */
    movq    %rdx, %r11            /* D_ptr */
    /* but stride_C in %r11 overwritten! Fix: stride_C in %r12? No %r12=ni.
     * Use %r15 for stride_C? No %r15=nl.
     * Actually stride_C already in %r11. We need another reg for D_ptr.
     * Use %r8 for C_ptr, %r9 for D_ptr, %r10 for C_row, %r11 for stride_C.
     * But %r9 used for vec_cnt. Use %r14 for vec_cnt (free, nk dead).
     */
    /* Re‑do register assignment for this block: */
    /* %r14 = vec_cnt, %r8 = C_ptr, %r9 = D_ptr */
    movq    %r15, %r14;  shrq $2, %r14
    testq   %r14, %r14
    jz      .L_p3_scalar_l
    movq    %r10, %r8
    movq    %rdx, %r9
.L_p3_vec_l:
    vmovupd (%r8), %ymm0
    vmovupd (%r9), %ymm1
    vmulpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)
    addq    $32, %r8
    addq    $32, %r9
    decq    %r14
    jnz     .L_p3_vec_l

    /* scalar l‑tail */
.L_p3_scalar_l:
    movq    %r15, %r14
    andq    $3, %r14
    testq   %r14, %r14
    jz      .L_p3_jnext
    movq    %r10, %r8
    movq    %rdx, %r9
.L_p3_scloop:
    movsd   (%r8), %xmm0
    mulsd   %xmm4, %xmm0
    addsd   (%r9), %xmm0
    movsd   %xmm0, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %r14
    jnz     .L_p3_scloop

.L_p3_jnext:
    addq    %r11, %r10            /* C_row += stride_C */
    incq    %rsi
    jmp     .L_p3_jloop
.L_p3_jdone:

    addq    %rdi, %rax            /* tmp_row += stride_tmp */
    addq    %r11, %rdx            /* D_row   += stride_D (=stride_C) */
    incq    %rcx
    jmp     .L_p3_outer
.L_p3_done:

/* -------------------------------------------------------------
 *  Epilogue
 * ----------------------------------------------------------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
