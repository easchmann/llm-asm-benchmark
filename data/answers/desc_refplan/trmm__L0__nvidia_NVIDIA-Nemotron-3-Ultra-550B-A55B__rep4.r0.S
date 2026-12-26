/* trmm.S - AVX2 implementation of triangular matrix-matrix multiply */
#include <linux/unistd.h>  // Not strictly needed but harmless

.section .text
.p2align 4
.globl trmm
.type trmm, @function

trmm:
    /* Prologue: save callee-saved registers */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    /* Registers on entry (System V AMD64 ABI):
       rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B */

    /* Broadcast alpha to all lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* r13 = n * 8 (row stride of B in bytes) */
    mov     %rsi, %r13
    shl     $3, %r13

    /* r14 = m * 8 (row stride of A in bytes) */
    mov     %rdi, %r14
    shl     $3, %r14

    /* r12 = n rounded down to multiple of 4 */
    mov     %rsi, %r12
    and     $-4, %r12

    /* r9 = i (row index), start at 0 */
    xor     %r9, %r9

    /* r8 = pointer to current row i of B (B + i * n * 8) */
    mov     %rcx, %r8

.outer_loop:
    cmp     %rdi, %r9
    jge     .outer_done

    /* Set up k loop: k = i + 1 */
    mov     %r9, %r11
    inc     %r11

    /* r10 = pointer to row k of B = B + k * n * 8 */
    mov     %r11, %r10
    imul    %r13, %r10
    add     %rcx, %r10

    /* rax = pointer to A[k][i] = A + (k * m + i) * 8 */
    mov     %r11, %rax
    imul    %rdi, %rax          /* rax = k * m */
    add     %r9, %rax           /* rax = k * m + i */
    shl     $3, %rax            /* *8 */
    add     %rdx, %rax          /* rax = A + (k*m+i)*8 */

.k_loop:
    cmp     %rdi, %r11
    jge     .k_done

    /* Broadcast A[k][i] to ymm2 */
    vbroadcastsd (%rax), %ymm2

    /* Vectorized j loop (4 doubles per iteration) */
    xor     %rbx, %rbx          /* j = 0 */

.j_vec_loop:
    cmp     %r12, %rbx
    jge     .j_vec_done

    /* Load B[i][j:j+3] */
    vmovupd (%r8,%rbx,8), %ymm3
    /* Load B[k][j:j+3] */
    vmovupd (%r10,%rbx,8), %ymm4
    /* Multiply by A[k][i] */
    vmulpd  %ymm2, %ymm4, %ymm4
    /* Accumulate into B[i] */
    vaddpd  %ymm4, %ymm3, %ymm3
    /* Store back */
    vmovupd %ymm3, (%r8,%rbx,8)

    add     $4, %rbx
    jmp     .j_vec_loop

.j_vec_done:
    /* Scalar tail for remaining columns */
.j_scalar_loop:
    cmp     %rsi, %rbx
    jge     .j_scalar_done

    movsd   (%r8,%rbx,8), %xmm3
    movsd   (%r10,%rbx,8), %xmm4
    mulsd   %xmm2, %xmm4        /* xmm2 holds A[k][i] in low lane */
    addsd   %xmm4, %xmm3
    movsd   %xmm3, (%r8,%rbx,8)

    inc     %rbx
    jmp     .j_scalar_loop

.j_scalar_done:
    /* Next k */
    inc     %r11
    add     %r13, %r10          /* advance B row pointer by n*8 */
    add     %r14, %rax          /* advance A pointer by m*8 */
    jmp     .k_loop

.k_done:
    /* Scale row i by alpha */
    xor     %rbx, %rbx

.scale_vec_loop:
    cmp     %r12, %rbx
    jge     .scale_vec_done

    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    add     $4, %rbx
    jmp     .scale_vec_loop

.scale_vec_done:
.scale_scalar_loop:
    cmp     %rsi, %rbx
    jge     .scale_scalar_done

    movsd   (%r8,%rbx,8), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, (%r8,%rbx,8)

    inc     %rbx
    jmp     .scale_scalar_loop

.scale_scalar_done:
    /* Next i */
    inc     %r9
    add     %r13, %r8           /* advance B row pointer by n*8 */
    jmp     .outer_loop

.outer_done:
    /* Clean up AVX state */
    vzeroupper

    /* Epilogue: restore callee-saved registers */
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size trmm, .-trmm
