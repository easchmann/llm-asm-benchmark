/* syrk.s - SYRK: symmetric rank-k update
 * C := beta*C + alpha*A*A^T, lower triangle only.
 * x86-64, AVX2, System V ABI.
 */

.section .text
.globl syrk
.type syrk, @function
syrk:
    /* Prologue: save callee-saved rbx */
    push    %rbx

    /* Arguments:
     *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta,
     *   rdx = C, rcx = A
     */

    /* rbx = m rounded down to multiple of 4 */
    mov     %rsi, %rbx
    and     $-4, %rbx

    /* r9 = current row of C (starts at C) */
    mov     %rdx, %r9
    /* r8 = current row i of A (starts at A) */
    mov     %rcx, %r8
    /* rdx = i = 0 */
    xor     %rdx, %rdx

.outer_loop:
    cmp     %rdi, %rdx          /* i < n ? */
    jge     .end_outer

    /* Inner loop over j = 0 .. i */
    xor     %r11, %r11          /* j = 0 */
    mov     %rcx, %r10          /* r10 = row j of A (starts at A) */

.inner_loop:
    cmp     %rdx, %r11          /* j <= i ? */
    jg      .end_inner

    /* Dot product of row i (r8) and row j (r10) */
    xor     %rax, %rax          /* k = 0 */
    vxorpd  %ymm2, %ymm2, %ymm2 /* accumulator = 0 */

.vector_loop:
    cmp     %rbx, %rax          /* k < m_aligned ? */
    jge     .end_vector
    vmovupd (%r8,%rax,8), %ymm3      /* load 4 doubles from A[i][k] */
    vmovupd (%r10,%rax,8), %ymm4     /* load 4 doubles from A[j][k] */
    vmulpd  %ymm4, %ymm3, %ymm3      /* multiply */
    vaddpd  %ymm3, %ymm2, %ymm2      /* accumulate */
    add     $4, %rax
    jmp     .vector_loop

.end_vector:
    /* Reduce ymm2 (4 lanes) to a scalar in xmm2 */
    vextractf128 $1, %ymm2, %xmm4    /* high 128 bits */
    vaddpd  %xmm4, %xmm2, %xmm2      /* add high to low -> [a0+a2, a1+a3] */
    vhaddpd %xmm2, %xmm2, %xmm2      /* [ (a0+a2)+(a1+a3), ... ] */
    vhaddpd %xmm2, %xmm2, %xmm2      /* sum in low 64 bits */

    /* Scalar tail for k = m_aligned .. m-1 */
    vxorpd  %xmm4, %xmm4, %xmm4      /* scalar accumulator */

.tail_loop:
    cmp     %rsi, %rax          /* k < m ? */
    jge     .end_tail
    vmovsd  (%r8,%rax,8), %xmm3
    vmulsd  (%r10,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    inc     %rax
    jmp     .tail_loop

.end_tail:
    vaddsd  %xmm4, %xmm2, %xmm2      /* xmm2[0] = dot product */

    /* C[i][j] = beta * C[i][j] + alpha * dot */
    vmovsd  (%r9,%r11,8), %xmm3      /* load C[i][j] */
    vmulsd  %xmm1, %xmm3, %xmm3      /* beta * C[i][j] */
    vmulsd  %xmm0, %xmm2, %xmm2      /* alpha * dot */
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%r11,8)      /* store back */

    /* Next j */
    inc     %r11
    lea     (%r10,%rsi,8), %r10      /* advance row j pointer by m*8 */
    jmp     .inner_loop

.end_inner:
    /* Next i */
    inc     %rdx
    lea     (%r9,%rdi,8), %r9        /* advance C row by n*8 */
    lea     (%r8,%rsi,8), %r8        /* advance A row by m*8 */
    jmp     .outer_loop

.end_outer:
    pop     %rbx
    vzeroupper
    ret

.size syrk, .-syrk
