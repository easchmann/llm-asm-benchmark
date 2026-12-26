/* trmm.S - AVX implementation of trmm */
#include <linux/asm.h>

.text
.global trmm
.type trmm, @function

trmm:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12

    /* rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B */

    /* r12 = n & -4 (vector loop limit) */
    movq    %rsi, %r12
    andq    $-4, %r12

    /* Broadcast alpha to all lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* i = 0 */
    xorq    %r9, %r9

    /* r8 = pointer to row i of B = B + i * n * 8 = rcx initially */
    movq    %rcx, %r8

.outer_loop:
    cmpq    %rdi, %r9
    jge     .end_outer

    /* k = i + 1 */
    leaq    1(%r9), %r11
    cmpq    %rdi, %r11
    jge     .scale_row

    /* r10 = B + k * n * 8 */
    movq    %r11, %r10
    imulq   %rsi, %r10
    salq    $3, %r10
    addq    %rcx, %r10

    /* rax = A + (k * m + i) * 8 */
    movq    %r11, %rax
    imulq   %rdi, %rax
    addq    %r9, %rax
    salq    $3, %rax
    addq    %rdx, %rax

.k_loop:
    /* Broadcast A[k][i] once per k */
    vbroadcastsd (%rax), %ymm2

    /* Vector loop over j = 0 .. r12-1 step 4 */
    xorq    %rbx, %rbx
    testq   %r12, %r12
    jz      .scalar_k_loop

.vector_k_loop:
    vmovupd (%r8,%rbx,8), %ymm3          /* load B[i][j..j+3] */
    vmovupd (%r10,%rbx,8), %ymm4         /* load B[k][j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4          /* ymm4 = A[k][i] * B[k][j] */
    vaddpd  %ymm4, %ymm3, %ymm3          /* ymm3 += ymm4 */
    vmovupd %ymm3, (%r8,%rbx,8)          /* store back to B[i][j] */
    addq    $4, %rbx
    cmpq    %r12, %rbx
    jl      .vector_k_loop

.scalar_k_loop:
    cmpq    %rsi, %rbx
    jge     .k_loop_end

.scalar_k_loop_body:
    vmovsd  (%r8,%rbx,8), %xmm3          /* load B[i][j] */
    vmovsd  (%r10,%rbx,8), %xmm4         /* load B[k][j] */
    vmulsd  %xmm2, %xmm4, %xmm4          /* xmm4 = A[k][i] * B[k][j] */
    vaddsd  %xmm4, %xmm3, %xmm3          /* xmm3 += xmm4 */
    vmovsd  %xmm3, (%r8,%rbx,8)          /* store back */
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .scalar_k_loop_body

.k_loop_end:
    /* Next k */
    incq    %r11
    cmpq    %rdi, %r11
    jge     .scale_row

    /* rax += m*8, r10 += n*8 */
    leaq    (%rax,%rdi,8), %rax
    leaq    (%r10,%rsi,8), %r10
    jmp     .k_loop

.scale_row:
    /* Scale row i by alpha */
    xorq    %rbx, %rbx
    testq   %r12, %r12
    jz      .scalar_scale

.vector_scale:
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq    $4, %rbx
    cmpq    %r12, %rbx
    jl      .vector_scale

.scalar_scale:
    cmpq    %rsi, %rbx
    jge     .next_i

.scalar_scale_body:
    vmovsd  (%r8,%rbx,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8,%rbx,8)
    incq    %rbx
    cmpq    %rsi, %rbx
    jl      .scalar_scale_body

.next_i:
    /* Advance to next row: r8 += n*8, i++ */
    leaq    (%r8,%rsi,8), %r8
    incq    %r9
    jmp     .outer_loop

.end_outer:
    /* Epilogue */
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

.size trmm, .-trmm
