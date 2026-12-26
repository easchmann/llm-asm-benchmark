/* trmm.S - x86-64 AVX implementation of triangular matrix-matrix multiply */
#include <sys/asm.h>

.text
.globl trmm
.type trmm,@function
trmm:
    /* Callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* Broadcast alpha to all lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* r12 = n & -4  (number of columns for vector loop) */
    movq    %rsi, %r12
    andq    $-4, %r12

    /* r13 = m * 8  (byte stride of A rows) */
    movq    %rdi, %r13
    salq    $3, %r13

    /* r14 = n * 8  (byte stride of B rows) */
    movq    %rsi, %r14
    salq    $3, %r14

    /* r8 = pointer to current row of B (starts at B) */
    movq    %rcx, %r8

    /* r9 = row index i */
    xorq    %r9, %r9

.L_i_loop:
    cmpq    %rdi, %r9
    jge     .L_i_done

    /* rax = &A[(i+1)*m + i] = A + (i+1)*m8 + i*8 */
    movq    %r9, %rax
    imulq   %r13, %rax        /* i * m8 */
    addq    %rdx, %rax        /* A + i*m8 */
    addq    %r13, %rax        /* + m8 */
    leaq    (%rax,%r9,8), %rax /* + i*8 */

    /* r10 = &B[(i+1)*n] = B + (i+1)*n8 */
    movq    %r9, %r10
    imulq   %r14, %r10        /* i * n8 */
    addq    %rcx, %r10        /* B + i*n8 */
    addq    %r14, %r10        /* + n8 */

    /* r11 = k = i+1 */
    leaq    1(%r9), %r11

.L_k_loop:
    cmpq    %rdi, %r11
    jge     .L_k_done

    /* Broadcast A[k][i] to ymm2 */
    vbroadcastsd (%rax), %ymm2

    /* Vector part: j = 0 .. r12-1 step 4 */
    xorq    %rbx, %rbx
.L_j_vec_loop:
    cmpq    %r12, %rbx
    jge     .L_j_vec_done

    vmovupd (%r8,%rbx,8), %ymm3      /* B[i][j] */
    vmovupd (%r10,%rbx,8), %ymm4     /* B[k][j] */
    vmulpd  %ymm2, %ymm4, %ymm4      /* A[k][i] * B[k][j] */
    vaddpd  %ymm4, %ymm3, %ymm3      /* B[i][j] += ... */
    vmovupd %ymm3, (%r8,%rbx,8)      /* store B[i][j] */

    addq    $4, %rbx
    jmp     .L_j_vec_loop
.L_j_vec_done:

    /* Scalar tail: j = r12 .. n-1 */
.L_j_scalar_loop:
    cmpq    %rsi, %rbx
    jge     .L_j_scalar_done

    vmovsd  (%r8,%rbx,8), %xmm3      /* B[i][j] */
    vmovsd  (%r10,%rbx,8), %xmm4     /* B[k][j] */
    vmulsd  %xmm2, %xmm4, %xmm4      /* A[k][i] * B[k][j] */
    vaddsd  %xmm4, %xmm3, %xmm3      /* B[i][j] += ... */
    vmovsd  %xmm3, (%r8,%rbx,8)      /* store B[i][j] */

    incq    %rbx
    jmp     .L_j_scalar_loop
.L_j_scalar_done:

    /* Advance to next k */
    addq    %r13, %rax       /* A pointer advances by m8 */
    addq    %r14, %r10       /* B_k pointer advances by n8 */
    incq    %r11
    jmp     .L_k_loop
.L_k_done:

    /* Scale row i by alpha */
    xorq    %rbx, %rbx
.L_scale_vec_loop:
    cmpq    %r12, %rbx
    jge     .L_scale_vec_done

    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq    $4, %rbx
    jmp     .L_scale_vec_loop
.L_scale_vec_done:

.L_scale_scalar_loop:
    cmpq    %rsi, %rbx
    jge     .L_scale_scalar_done

    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)

    incq    %rbx
    jmp     .L_scale_scalar_loop
.L_scale_scalar_done:

    /* Advance to next row i */
    addq    %r14, %r8        /* B_i pointer advances by n8 */
    incq    %r9
    jmp     .L_i_loop
.L_i_done:

    /* Restore callee-saved registers */
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

    vzeroupper
    ret

.size trmm, .-trmm
