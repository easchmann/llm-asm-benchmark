/* atax.S - AVX implementation of atax: y = A^T * (A * x) */
/* GNU assembler, AT&T syntax, x86-64 Linux, System V ABI */

#include <asm/unistd.h>

.section .text
.global atax
.type   atax, @function

atax:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments into callee-saved registers */
    movq    %rdi, %r12        /* r12 = m */
    movq    %rsi, %r13        /* r13 = n */
    movq    %rdx, %r14        /* r14 = A (base) */
    movq    %rcx, %r15        /* r15 = x (base) */
    movq    %r8,  %rbx        /* rbx = y (base) */
    movq    %r9,  %rbp        /* rbp = tmp (base) */

    /* Compute constants: n_vec = n/4, n_rem = n%4, row_stride = n*8 */
    movq    %r13, %rax
    movq    $4, %rcx
    xorq    %rdx, %rdx
    divq    %rcx              /* rax = n_vec, rdx = n_rem */
    movq    %rax, %r8         /* r8 = n_vec */
    movq    %rdx, %r9         /* r9 = n_rem */

    movq    %r13, %r11
    shlq    $3, %r11          /* r11 = row_stride = n * 8 */

    /* ------------------------------------------------------------
     * Step 1: tmp = A * x   (size m)
     * ---------------------------------------------------------- */
    movq    %r12, %rax        /* outer loop counter = m */
    movq    %r14, %rdx        /* rdx = row_ptr = A */
    movq    %rbp, %r10        /* r10 = tmp_ptr = tmp */

.Lstep1_outer:
    vxorpd  %ymm0, %ymm0, %ymm0       /* zero accumulator */

    /* Set up pointers for vector loop */
    movq    %rdx, %rsi        /* rsi = row_ptr */
    movq    %r15, %rdi        /* rdi = x */

    testq   %r8, %r8
    jz      .Lstep1_remainder
    movq    %r8, %rcx         /* rcx = n_vec */

.Lstep1_vec_loop:
    vmovupd (%rsi), %ymm1     /* load 4 doubles from A */
    vmovupd (%rdi), %ymm2     /* load 4 doubles from x */
    vmulpd  %ymm2, %ymm1, %ymm1   /* multiply */
    vaddpd  %ymm1, %ymm0, %ymm0   /* accumulate */
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lstep1_vec_loop

    /* Horizontal reduction of ymm0 -> xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0    /* sum in low 64 bits of xmm0 */

.Lstep1_remainder:
    testq   %r9, %r9
    jz      .Lstep1_store
    movq    %r9, %rcx         /* rcx = n_rem */

.Lstep1_scalar_loop:
    vmovsd  (%rsi), %xmm1
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lstep1_scalar_loop

.Lstep1_store:
    vmovsd  %xmm0, (%r10)     /* store tmp[i] */
    addq    $8, %r10          /* tmp_ptr += 8 */
    addq    %r11, %rdx        /* row_ptr += row_stride */
    decq    %rax
    jnz     .Lstep1_outer

    /* ------------------------------------------------------------
     * Step 2: y = A^T * tmp   (size n)
     * ---------------------------------------------------------- */
    /* Zero y array */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rbx, %rsi        /* rsi = y pointer */

    testq   %r8, %r8
    jz      .Lstep2_zero_rem
    movq    %r8, %rcx
.Lstep2_zero_vec:
    vmovupd %ymm0, (%rsi)
    addq    $32, %rsi
    decq    %rcx
    jnz     .Lstep2_zero_vec

.Lstep2_zero_rem:
    testq   %r9, %r9
    jz      .Lstep2_zero_done
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r9, %rcx
.Lstep2_zero_scalar:
    vmovsd  %xmm0, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lstep2_zero_scalar

.Lstep2_zero_done:
    /* Outer product accumulation: for each row i, y += A[i]^T * tmp[i] */
    movq    %r14, %rdx        /* rdx = row_ptr = A */
    movq    %rbp, %r10        /* r10 = tmp_ptr = tmp */

    /* Use r12 (m) as outer loop counter directly */
.Lstep2_outer:
    vbroadcastsd (%r10), %ymm1    /* broadcast tmp[i] to all lanes */

    movq    %rdx, %rsi        /* rsi = row_ptr */
    movq    %rbx, %rdi        /* rdi = y pointer */

    testq   %r8, %r8
    jz      .Lstep2_remainder
    movq    %r8, %rcx
.Lstep2_vec_loop:
    vmovupd (%rsi), %ymm2     /* load A[i, j*4..j*4+3] */
    vmulpd  %ymm1, %ymm2, %ymm2   /* multiply by tmp[i] */
    vaddpd  (%rdi), %ymm2, %ymm2  /* add y[j*4..j*4+3] */
    vmovupd %ymm2, (%rdi)     /* store back */
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rcx
    jnz     .Lstep2_vec_loop

.Lstep2_remainder:
    testq   %r9, %r9
    jz      .Lstep2_next_row
    movq    %r9, %rcx
    /* xmm1 holds tmp[i] in low lane (from vbroadcastsd) */
.Lstep2_scalar_loop:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdi), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lstep2_scalar_loop

.Lstep2_next_row:
    addq    %r11, %rdx        /* row_ptr += row_stride */
    addq    $8, %r10          /* tmp_ptr += 8 */
    decq    %r12
    jnz     .Lstep2_outer

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size   atax, .-atax
