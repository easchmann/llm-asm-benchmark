#include <immintrin.h>
#include <stddef.h>

.text
.balign 32
.globl atax
.type atax, @function
atax:
    /*--------------------------------------------------------------
     * Registers (System V AMD64 ABI):
     *   RDI = m               (rows of A)
     *   RSI = n               (cols of A)
     *   RDX = A               (m x n, row-major)
     *   RCX = x               (n elements)
     *   R8  = y               (n elements, output)
     *   R9  = tmp             (m elements, scratch)
     *--------------------------------------------------------------*/

    /* ---- prologue: save non-volatile registers we clobber ---- */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12        /* r12 = m */
    movq    %rsi, %r13        /* r13 = n */
    movq    %rdx, %r14        /* r14 = A */
    movq    %rcx, %r15        /* r15 = x */
    /* r8  = y   (already in r8) */
    /* r9  = tmp (already in r9) */

    /* ---- 1) zero y[0..n-1] ----------------------------------- */
    xorq    %rax, %rax
    testq   %r13, %r13
    jz      .L_y_done         /* n==0 not possible per spec, but keep it safe */
    pxor    %xmm0, %xmm0
    movq    %r13, %rcx
    shrq    $3, %rcx          /* n/8 */
    testq   %rcx, %rcx
    jz      .L_y_scalar
.L_y_vec:
    vmovupd %ymm0, (%r8)
    addq    $32, %r8
    decq    %rcx
    jnz     .L_y_vec
.L_y_scalar:
    movq    %r13, %rcx
    andq    $7, %rcx
    testq   %rcx, %rcx
    jz      .L_y_done
    movq    %r8, %rdi
    rep stosq
.L_y_done:

    /* ---- 2) main double loop --------------------------------- */
    /* r12 = m (rows) */
    /* r13 = n (cols) */
    /* r14 = A */
    /* r15 = x */
    /* r8  = y  (now points after zeroing, need original) */
    /* r9  = tmp */

    movq    %r9, %rbp         /* rbp = tmp base */
    movq    %r8, %r10         /* r10 = y base (save) */
    movq    $0, %r11          /* row index i = 0 */

.L_outer:
    /* ---- 2a) tmp[i] = dot(A[i,:], x) -------------------------- */
    movq    %r11, %rax
    imulq   %r13, %rax        /* rax = i*n */
    leaq    (%r14,%rax,8), %rsi   /* rsi = &A[i][0] */
    /* vector dot product */
    vxorpd  %ymm0, %ymm0, %ymm0    /* sum0 = 0 */
    vxorpd  %ymm1, %ymm1, %ymm1    /* sum1 = 0 (for unroll) */
    movq    %r13, %rcx
    shrq    $4, %rcx                  /* n/16 (since 2 ymm = 8 doubles each) */
    testq   %rcx, %rcx
    jz      .L_dot_tail
.L_dot_vec:
    vmovupd (%rsi), %ymm2
    vmovupd (%r15), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm2
    vmovupd 32(%r15), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1

    addq    $64, %rsi
    addq    $64, %r15
    decq    %rcx
    jnz     .L_dot_vec
    /* horizontal add ymm0 + ymm1 */
    vaddpd  %ymm1, %ymm0, %ymm0
    /* reduce ymm0 to scalar */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    jmp     .L_dot_store
.L_dot_tail:
    /* scalar tail */
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r13, %rcx
    andq    $15, %rcx
    testq   %rcx, %rcx
    jz      .L_dot_store
.L_dot_scalar:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%r15), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %r15
    decq    %rcx
    jnz     .L_dot_scalar
.L_dot_store:
    /* restore x pointer */
    movq    %r15, %rdx
    subq    %r13, %rdx
    shlq    $3, %rdx
    subq    %rdx, %r15
    /* store tmp[i] */
    vmovsd  %xmm0, (%rbp,%r11,8)

    /* ---- 2b) y += A[i,:] * tmp[i] ----------------------------- */
    vmovsd  (%rbp,%r11,8), %xmm0        /* tmp[i] */
    vbroadcastsd %xmm0, %ymm0           /* broadcast to ymm0 */
    /* r10 = y base, rsi = &A[i][0] (already) */
    movq    %r13, %rcx
    shrq    $4, %rcx                  /* n/16 */
    testq   %rcx, %rcx
    jz      .L_axpy_tail
.L_axpy_vec:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r10), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10)

    vmovupd 32(%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd 32(%r10), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, 32(%r10)

    addq    $64, %rsi
    addq    $64, %r10
    decq    %rcx
    jnz     .L_axpy_vec
.L_axpy_tail:
    movq    %r13, %rcx
    andq    $15, %rcx
    testq   %rcx, %rcx
    jz      .L_next_row
.L_axpy_scalar:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r10), %xmm1, %xmm1
    vmovsd  %xmm1, (%r10)
    addq    $8, %rsi
    addq    $8, %r10
    decq    %rcx
    jnz     .L_axpy_scalar

.L_next_row:
    incq    %r11
    cmpq    %r12, %r11
    jne     .L_outer

    /* ---- epilogue ---- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size atax, .-atax
