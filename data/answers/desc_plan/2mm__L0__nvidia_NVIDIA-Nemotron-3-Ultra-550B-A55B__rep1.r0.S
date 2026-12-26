/* mm2.S - x86-64 AVX2 implementation of the double-precision matrix kernel
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 * Computes:
 *   tmp = alpha * A * B          (tmp is ni x nj, A is ni x nk, B is nk x nj)
 *   D   = beta * D + tmp * C     (D is ni x nl, C is nj x nl)
 *
 * All matrices are row-major.  Uses AVX2 (YMM, 4 doubles per vector).
 * No AVX-512.  No external calls.  GNU assembler, AT&T syntax.
 */

#include <asm/unistd.h>

        .text
        .globl  mm2
        .type   mm2, @function
        .align  32

mm2:
/* =====================================================================
 * Prologue: save callee-saved registers and capture stack arguments
 * ===================================================================*/
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

/* After 6 pushes (48 bytes), original stack arguments are at:
 *   B  = 8(%rsp)   -> now at 56(%rsp)
 *   C  = 16(%rsp)  -> now at 64(%rsp)
 *   D  = 24(%rsp)  -> now at 72(%rsp)
 */

/* =====================================================================
 * Argument register mapping (System V AMD64 ABI)
 * =====================================================================
 *   RDI = ni        RSI = nj        RDX = nk        RCX = nl
 *   XMM0 = alpha    XMM1 = beta
 *   R8  = tmp       R9  = A
 *   Stack: B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
 *
 * Persistent copies in callee-saved registers:
 *   R12 = ni, R13 = nj, R14 = nk, R15 = nl
 *   RBX = tmp base, RBP = A base (first kernel), reused as C_row (second)
 * =====================================================================*/
        movq    %rdi, %r12          # ni
        movq    %rsi, %r13          # nj
        movq    %rdx, %r14          # nk
        movq    %rcx, %r15          # nl
        movq    %r8,  %rbx          # tmp base
        movq    %r9,  %rbp          # A base (first kernel)

        /* Load stack arguments B, C, D */
        movq    56(%rsp), %r8       # B base
        movq    64(%rsp), %r9       # C base
        movq    72(%rsp), %r10      # D base

/* =====================================================================
 * Broadcast alpha and beta to YMM registers
 * =====================================================================*/
        vbroadcastsd    %xmm0, %ymm0        # ymm0 = alpha (4 copies)
        vbroadcastsd    %xmm1, %ymm1        # ymm1 = beta  (4 copies)

/* =====================================================================
 * Precompute byte strides
 * =====================================================================*/
        leaq    (%r13,%r13,3), %rax       # rax = nj * 4
        salq    $1, %rax                  # rax = nj * 8  (NJ8)
        leaq    (%r14,%r14,3), %rcx       # rcx = nk * 4
        salq    $1, %rcx                  # rcx = nk * 8  (NK8)

/* =====================================================================
 * FIRST KERNEL:  tmp = alpha * A * B
 *   tmp (ni x nj), A (ni x nk), B (nk x nj)
 *   Outer i (rsi), middle k (rdi), inner j (rdx)
 * =====================================================================*/

        /* Running pointers */
        movq    %rbx, %r11                # r11 = tmp_row (starts at tmp)
        movq    %rbp, %r9                 # r9  = A_row   (starts at A)

        xorq    %rsi, %rsi                # i = 0
.L_outer_i_1:
        cmpq    %r12, %rsi
        jge     .L_done_i_1

        /* ---------- Zero tmp_row (length nj) ---------- */
        xorq    %rdx, %rdx                # byte index j = 0
        vxorpd  %ymm2, %ymm2, %ymm2       # zero vector
.L_zero_vec:
        leaq    32(%rdx), %r8
        cmpq    %rax, %r8                 # rdx+32 <= NJ8 ?
        jg      .L_zero_scalar
        vmovupd %ymm2, (%r11,%rdx)
        addq    $32, %rdx
        jmp     .L_zero_vec
.L_zero_scalar:
        cmpq    %rax, %rdx                # rdx < NJ8 ?
        jge     .L_zero_done
        vmovsd  %xmm2, (%r11,%rdx)        # store scalar zero
        addq    $8, %rdx
        jmp     .L_zero_scalar
.L_zero_done:

        /* ---------- Middle loop over k ---------- */
        movq    %r8, %r10                 # r10 = B_row (starts at B)
        xorq    %rdi, %rdi                # k = 0
.L_middle_k:
        cmpq    %r14, %rdi
        jge     .L_done_k

        /* Load A[i,k] and broadcast * alpha */
        vmovsd  (%r9,%rdi,8), %xmm3       # load A[i,k]
        vbroadcastsd %xmm3, %ymm3
        vmulpd  %ymm0, %ymm3, %ymm3       # ymm3 = alpha * A[i,k]

        /* ---------- Inner loop over j (vector) ---------- */
        xorq    %rdx, %rdx                # j byte offset = 0
.L_inner_j_vec:
        leaq    32(%rdx), %r8
        cmpq    %rax, %r8                 # rdx+32 <= NJ8 ?
        jg      .L_inner_j_scalar
        vmovupd (%r10,%rdx), %ymm4        # load B[k, j..j+3]
        vmovupd (%r11,%rdx), %ymm2        # load tmp[i, j..j+3]
        vfmadd231pd %ymm4, %ymm3, %ymm2   # tmp += alpha*A*B
        vmovupd %ymm2, (%r11,%rdx)        # store
        addq    $32, %rdx
        jmp     .L_inner_j_vec

.L_inner_j_scalar:
        cmpq    %rax, %rdx                # rdx < NJ8 ?
        jge     .L_done_j
        vmovsd  (%r10,%rdx), %xmm4        # load B[k,j]
        vmovsd  (%r11,%rdx), %xmm2        # load tmp[i,j]
        vmulsd  %xmm3, %xmm4, %xmm4       # xmm4 = alpha*A*B (low)
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, (%r11,%rdx)        # store
        addq    $8, %rdx
        jmp     .L_inner_j_scalar

.L_done_j:
        addq    %rax, %r10                # B_row += NJ8
        incq    %rdi
        jmp     .L_middle_k

.L_done_k:
        addq    %rax, %r11                # tmp_row += NJ8
        addq    %rcx, %r9                 # A_row   += NK8
        incq    %rsi
        jmp     .L_outer_i_1

.L_done_i_1:

/* =====================================================================
 * SECOND KERNEL:  D = beta * D + tmp * C
 *   D (ni x nl), tmp (ni x nj), C (nj x nl)
 *   Outer i (rsi), inner j_vec (rdx), middle k (rdi)
 * =====================================================================*/

        /* Reload C and D bases (r9, r10 already hold them) */
        movq    %rbx, %r11                # r11 = tmp_row (starts at tmp)
        /* r10 already = D base (D_row) */
        /* r9  already = C base */

        /* Strides */
        leaq    (%r15,%r15,3), %rax       # rax = nl * 4
        salq    $1, %rax                  # rax = nl * 8  (NL8)
        movq    %rax, %r8                 # save NL8 in r8
        /* NJ8 already in %rax? No, %rax overwritten. Recompute NJ8 in %rcx */
        leaq    (%r13,%r13,3), %rcx       # rcx = nj * 4
        salq    $1, %rcx                  # rcx = nj * 8  (NJ8)

        xorq    %rsi, %rsi                # i = 0
.L_outer_i_2:
        cmpq    %r12, %rsi
        jge     .L_done_i_2

        /* Loop over j in chunks of 4 (vector columns) */
        xorq    %rdx, %rdx                # byte offset j = 0
.L_j_vec_loop:
        leaq    32(%rdx), %rax
        cmpq    %r8, %rax                 # rdx+32 <= NL8 ?
        jg      .L_j_scalar_loop

        /* Load D[i, j..j+3] and multiply by beta */
        vmovupd (%r10,%rdx), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2       # ymm2 = beta * D

        /* Middle loop over k */
        movq    %r9, %rbp                 # rbp = C_row (starts at C)
        xorq    %rdi, %rdi                # k = 0
.L_k_loop_vec:
        cmpq    %r13, %rdi
        jge     .L_done_k_vec

        /* Broadcast tmp[i,k] */
        vmovsd  (%r11,%rdi,8), %xmm3
        vbroadcastsd %xmm3, %ymm3

        /* Load C[k, j..j+3] */
        vmovupd (%rbp,%rdx), %ymm4

        /* FMA: ymm2 += ymm3 * ymm4 */
        vfmadd231pd %ymm4, %ymm3, %ymm2

        addq    %r8, %rbp                 # C_row += NL8
        incq    %rdi
        jmp     .L_k_loop_vec

.L_done_k_vec:
        vmovupd %ymm2, (%r10,%rdx)        # store D[i, j..j+3]
        addq    $32, %rdx
        jmp     .L_j_vec_loop

/* ---------- Scalar remainder over j (1-3 elements) ---------- */
.L_j_scalar_loop:
        cmpq    %r8, %rdx                 # rdx < NL8 ?
        jge     .L_done_j_loop

        /* Load D[i,j] * beta */
        vmovsd  (%r10,%rdx), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2

        movq    %r9, %rbp                 # C_row = C
        xorq    %rdi, %rdi                # k = 0
.L_k_loop_scalar:
        cmpq    %r13, %rdi
        jge     .L_done_k_scalar

        vmovsd  (%r11,%rdi,8), %xmm3      # tmp[i,k]
        vmovsd  (%rbp,%rdx), %xmm4        # C[k,j]
        vmulsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2

        addq    %r8, %rbp                 # C_row += NL8
        incq    %rdi
        jmp     .L_k_loop_scalar

.L_done_k_scalar:
        vmovsd  %xmm2, (%r10,%rdx)        # store D[i,j]
        addq    $8, %rdx
        jmp     .L_j_scalar_loop

.L_done_j_loop:
        addq    %rcx, %r11                # tmp_row += NJ8
        addq    %r8,  %r10                # D_row   += NL8
        incq    %rsi
        jmp     .L_outer_i_2

.L_done_i_2:

/* =====================================================================
 * Epilogue
 * =====================================================================*/
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2
