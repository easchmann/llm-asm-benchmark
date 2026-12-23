/* syrk.S - Compute C = alpha * A * A^T + beta * C on the lower triangle of C.
 * C is n x n, A is n x m, both row-major.
 * Only the lower triangle (j <= i) is updated.
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 */
.section .text
.globl syrk
.type syrk, @function
syrk:
    push    %rbx                /* rbx is callee-saved; will hold m & -4 */

    mov     %rsi, %rbx          /* rbx = m */
    and     $~3, %rbx           /* rbx = m rounded down to multiple of 4 */

    mov     %rdx, %r9           /* r9 = base of C (current row pointer) */
    xor     %rdx, %rdx          /* rdx = i = 0 */
    mov     %rcx, %r8           /* r8 = base of A (row i pointer) */

.outer_loop:
    cmp     %rdi, %rdx          /* i < n ? */
    jge     .done

    xor     %r11, %r11          /* r11 = j = 0 */
    mov     %rcx, %r10          /* r10 = row j pointer (starts at A) */

.inner_loop:
    cmp     %rdx, %r11          /* j <= i ? */
    jg      .inner_done

    /* Compute dot product of row i (r8) and row j (r10) */
    vxorpd  %ymm2, %ymm2, %ymm2 /* zero vector accumulator */
    xor     %rax, %rax          /* rax = k = 0 */

.vector_loop:
    cmp     %rbx, %rax          /* k < m_vector ? */
    jge     .vector_done
    vmovupd (%r8,%rax,8), %ymm3         /* load 4 doubles from A[i][k] */
    vmulpd  (%r10,%rax,8), %ymm3, %ymm3 /* multiply by A[j][k] */
    vaddpd  %ymm3, %ymm2, %ymm2         /* accumulate */
    add     $4, %rax
    jmp     .vector_loop

.vector_done:
    /* Reduce ymm2 (4 lanes) to scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2         /* xmm2[0] = sum of 4 lanes */

    /* Scalar tail for k = m_vector .. m-1 */
    vxorpd  %xmm4, %xmm4, %xmm4         /* scalar accumulator */
.scalar_loop:
    cmp     %rsi, %rax          /* k < m ? */
    jge     .scalar_done
    vmovsd  (%r8,%rax,8), %xmm5
    vmulsd  (%r10,%rax,8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    inc     %rax
    jmp     .scalar_loop

.scalar_done:
    vaddsd  %xmm4, %xmm2, %xmm2         /* total dot product in xmm2 */

    /* C[i][j] = beta * C[i][j] + alpha * dot */
    vmovsd  (%r9,%r11,8), %xmm5         /* load C[i][j] */
    vmulsd  %xmm1, %xmm5, %xmm5         /* beta * C[i][j] */
    vmulsd  %xmm0, %xmm2, %xmm2         /* alpha * dot */
    vaddsd  %xmm2, %xmm5, %xmm5         /* new C[i][j] */
    vmovsd  %xmm5, (%r9,%r11,8)         /* store */

    inc     %r11                        /* j++ */
    lea     (%r10,%rsi,8), %r10         /* r10 += m * 8 (next row of A) */
    jmp     .inner_loop

.inner_done:
    lea     (%r9,%rdi,8), %r9           /* r9 += n * 8 (next row of C) */
    lea     (%r8,%rsi,8), %r8           /* r8 += m * 8 (next row of A) */
    inc     %rdx                        /* i++ */
    jmp     .outer_loop

.done:
    pop     %rbx
    vzeroupper
    ret
.size syrk, .-syrk
