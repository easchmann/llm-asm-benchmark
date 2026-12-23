/* mm2.S - AVX2 implementation of mm2 */
#include <sys/asm.h>

/* void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D) */

.text
.globl mm2
.type mm2, @function
mm2:
    /* --- Prologue: save callee-saved registers --- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* --- Load register arguments into callee-saved registers --- */
    movq    %rdi, %r12        /* ni  */
    movq    %rsi, %r13        /* nj  */
    movq    %rdx, %r14        /* nk  */
    movq    %rcx, %r15        /* nl  (save for Phase 2) */
    movq    %r8,  %rbx        /* tmp */
    movq    %r9,  %rbp        /* A   */

    /* --- Load stack arguments (7th, 8th, 9th) --- */
    /* After 6 pushes, RSP points to saved r15.
       Return address at 48(%rsp), B at 56(%rsp), C at 64(%rsp), D at 72(%rsp). */
    movq    56(%rsp), %r10    /* B */
    movq    64(%rsp), %r11    /* C */
    movq    72(%rsp), %r8     /* D */

    /* --- Save alpha, beta --- */
    movsd   %xmm0, %xmm2      /* alpha */
    movsd   %xmm1, %xmm3      /* beta  */

    /* --- Align stack to 16 bytes (6*8=48, +8=56≡8 mod16 → need 8 more) --- */
    subq    $8, %rsp

    /* --- Save nl (currently in r15) on stack --- */
    movq    %r15, (%rsp)

    /* --- Precompute nj_vec_cnt = nj >> 2 for Phase 1 --- */
    movq    %r13, %r15
    shrq    $2, %r15          /* r15 = nj_vec_cnt */

    /* ================================================================
     * Phase 1: tmp = alpha * A * B
     * ================================================================ */

    /* --- Zero tmp (ni x nj) --- */
    movq    %r12, %rsi        /* i-counter = ni */
    movq    %rbx, %rdi        /* tmp_row_start = tmp base */
.zero_i_loop:
    movq    %r15, %rax        /* vec counter = nj_vec_cnt */
    vxorpd  %ymm0, %ymm0, %ymm0
.zero_j_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     .zero_j_vec

    movq    %r13, %rax
    andq    $3, %rax          /* remainder count */
.zero_j_rem:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jnz     .zero_j_rem

    decq    %rsi
    jnz     .zero_i_loop

    /* --- Main multiplication loops --- */
    /* Strides and persistent pointers */
    movq    %r14, %rcx        /* k-counter = nk (r14 holds nk) */
    movq    %r14, %r9
    shlq    $3, %r9           /* r9 = A_row_stride = nk*8 */
    movq    %r13, %rdx
    shlq    $3, %rdx          /* rdx = B_stride = tmp_stride = nj*8 */

    movq    %rbp, %r14        /* r14 = A_col_start_base = A */
    /* r10 already holds B_row_start = B */
    movq    %rbx, %rdi        /* rdi = tmp_row_start = tmp */

.k_loop:
    movq    %r12, %rsi        /* i-counter = ni */
.i_loop:
    /* Load a = alpha * A[i][k] */
    vmovsd  (%r14), %xmm4
    mulsd   %xmm2, %xmm4
    vbroadcastsd %xmm4, %ymm2

    /* Advance persistent A_col_start for next i */
    addq    %r9, %r14

    /* Vectorized j-loop */
    movq    %rdi, %rax        /* tmp_ptr = tmp_row_start */
    movq    %r10, %r11        /* B_ptr = B_row_start */
    movq    %r15, %r8         /* vec counter = nj_vec_cnt */
.j_vec_loop:
    vmovupd (%r11), %ymm0     /* B[k][j:j+4] */
    vmovupd (%rax), %ymm1     /* tmp[i][j:j+4] */
    vfmadd231pd %ymm0, %ymm2, %ymm1   /* tmp += a * B */
    vmovupd %ymm1, (%rax)
    addq    $32, %r11
    addq    $32, %rax
    decq    %r8
    jnz     .j_vec_loop

    /* Remainder j-loop (scalar) */
    movq    %r13, %r8
    andq    $3, %r8
.j_rem_loop:
    vmovsd  (%r11), %xmm0
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %r11
    addq    $8, %rax
    decq    %r8
    jnz     .j_rem_loop

    /* Next i: advance tmp_row_start */
    addq    %rdx, %rdi
    decq    %rsi
    jnz     .i_loop

    /* Next k: advance B_row_start and A_col_start_base */
    addq    %rdx, %r10        /* B_row_start += B_stride */
    addq    $8, %r14          /* A_col_start_base += 8 */
    decq    %rcx
    jnz     .k_loop

    /* ================================================================
     * Phase 2: D = beta * D + tmp * C
     * ================================================================ */

    /* --- Reload C and D bases (overwritten in Phase 1) --- */
    /* After subq $8,%rsp, stack args are at 64(%rsp)=B, 72(%rsp)=C, 80(%rsp)=D */
    movq    72(%rsp), %r11    /* C base */
    movq    80(%rsp), %r8     /* D base */

    /* --- Reload nl and compute strides --- */
    movq    (%rsp), %r14      /* nl */
    movq    %r14, %r15
    shlq    $3, %r15          /* r15 = nl*8  (D_row_stride = C_row_stride) */
    movq    %r13, %rbp
    shlq    $3, %rbp          /* rbp = tmp_row_stride = nj*8 */

    /* --- Scale D by beta --- */
    vbroadcastsd %xmm3, %ymm3 /* ymm3 = beta (4 lanes) */
    movq    %r12, %rsi        /* i-counter = ni */
    movq    %r8, %rdi         /* D_row_start = D base */
.scale_i_loop:
    movq    %rdi, %rax        /* running pointer */
    movq    %r14, %rcx
    shrq    $2, %rcx          /* nl_vec_cnt */
.scale_j_vec:
    vmovupd (%rax), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    decq    %rcx
    jnz     .scale_j_vec

    movq    %r14, %rcx
    andq    $3, %rcx          /* remainder count */
.scale_j_rem:
    vmovsd  (%rax), %xmm0
    mulsd   %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .scale_j_rem

    addq    %r15, %rdi        /* next row start */
    decq    %rsi
    jnz     .scale_i_loop

    /* --- Accumulate tmp * C --- */
    movq    %r11, %r10        /* C_row = C base */
    movq    %rbx, %r9         /* tmp_row_start = tmp base */
    movq    %r8, %rdi         /* D_row_start = D base (saved for each k) */
    xorq    %rdx, %rdx        /* k_offset = 0 */
    movq    %r13, %rsi        /* k-counter = nj */

.k2_loop:
    movq    %r12, %rcx        /* i-counter = ni */
    movq    %r8, %rdi         /* running D_row = D base for this k */
.i2_loop:
    /* Load t = tmp[i][k] */
    vmovsd  (%r9,%rdx), %xmm4
    vbroadcastsd %xmm4, %ymm2

    /* Vectorized j-loop */
    movq    %r14, %rax
    shrq    $2, %rax          /* nl_vec_cnt */
    movq    %r10, %r11        /* C_ptr = C_row */
.j2_vec_loop:
    vmovupd (%r11), %ymm0
    vmovupd (%rdi), %ymm1
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%rdi)
    addq    $32, %r11
    addq    $32, %rdi
    decq    %rax
    jnz     .j2_vec_loop

    /* Remainder j-loop */
    movq    %r14, %rax
    andq    $3, %rax
.j2_rem_loop:
    vmovsd  (%r11), %xmm0
    vmovsd  (%rdi), %xmm1
    vmulsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %r11
    addq    $8, %rdi
    decq    %rax
    jnz     .j2_rem_loop

    /* Next i */
    addq    %r15, %rdi        /* D_row += nl*8 */
    addq    %rbp, %r9         /* tmp_row_start += nj*8 */
    decq    %rcx
    jnz     .i2_loop

    /* Next k */
    addq    %r15, %r10        /* C_row += nl*8 */
    addq    $8, %rdx          /* k_offset += 8 */
    decq    %rsi
    jnz     .k2_loop

    /* --- Epilogue --- */
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
