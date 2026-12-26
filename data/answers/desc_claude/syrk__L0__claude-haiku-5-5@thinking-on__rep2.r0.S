/* void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * SysV AMD64 arguments:
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * Only the lower triangle (j <= i) of C is touched. Each element is updated
 * with the same sequence of operations as the reference loop:
 *   C[i][j] = (C[i][j] * beta) + ((alpha * A[i][k]) * A[j][k]) for k = 0..m-1
 * No FMA is used, so rounding matches the scalar reference.
 * Two adjacent columns (j, j+1) are processed together with SSE2 packed
 * arithmetic. A single trailing diagonal element is handled with scalar code.
 */

    .text
    .globl syrk
    .type  syrk, @function

syrk:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    /* r8 = n, r9 = m */
    mov  %rdi, %r8
    mov  %rsi, %r9

    /* rdi = C row stride in bytes = n*8 */
    mov  %r8, %rdi
    shl  $3, %rdi

    /* rsi = A row stride in bytes = m*8 */
    mov  %r9, %rsi
    shl  $3, %rsi

    mov  %rdx, %r13              /* r13 = pointer to C row i */
    mov  %rcx, %r14              /* r14 = pointer to A row i */
    xor  %r10, %r10              /* r10 = i */

row_loop:
    cmp  %r8, %r10
    jge  all_done

    /* Scale lower part of row i: C[i][j] *= beta for j = 0..i */
    xor  %r11, %r11              /* j = 0 */
scale_loop:
    cmp  %r10, %r11
    jg   scale_done
    movsd (%r13,%r11,8), %xmm2
    mulsd %xmm1, %xmm2
    movsd %xmm2, (%r13,%r11,8)
    inc  %r11
    jmp  scale_loop
scale_done:

    /* Accumulation over k for j = 0..i */
    xor  %r11, %r11              /* j = 0 */
    mov  %rcx, %r15              /* r15 = pointer to A row j (j = 0) */

pair_loop:
    mov  %r11, %rbp
    inc  %rbp                    /* rbp = j + 1 */
    cmp  %r10, %rbp
    jg   tail                    /* j + 1 > i: at most one column left */

    /* Two columns j and j+1, both <= i */
    movupd (%r13,%r11,8), %xmm2  /* xmm2 = [C[i][j], C[i][j+1]] */
    lea  (%r15,%rsi), %rbx       /* rbx = pointer to A row j+1 */
    xor  %r12, %r12              /* k = 0 */
kp_loop:
    cmp  %r9, %r12
    jge  kp_done
    movsd (%r14,%r12,8), %xmm3   /* A[i][k] */
    mulsd %xmm0, %xmm3           /* t = alpha * A[i][k] */
    unpcklpd %xmm3, %xmm3        /* broadcast t to both lanes */
    movsd (%r15,%r12,8), %xmm4   /* A[j][k] */
    movhpd (%rbx,%r12,8), %xmm4  /* high lane = A[j+1][k] */
    mulpd %xmm3, %xmm4           /* [t*A[j][k], t*A[j+1][k]] */
    addpd %xmm4, %xmm2
    inc  %r12
    jmp  kp_loop
kp_done:
    movupd %xmm2, (%r13,%r11,8)

    lea  (%r15,%rsi,2), %r15     /* advance A row pointer by two rows */
    add  $2, %r11
    jmp  pair_loop

tail:
    /* Remaining single column j, only valid if j == i */
    cmp  %r10, %r11
    jg   row_next
    movsd (%r13,%r11,8), %xmm2
    xor  %r12, %r12
ks_loop:
    cmp  %r9, %r12
    jge  ks_done
    movsd (%r14,%r12,8), %xmm3   /* A[i][k] */
    mulsd %xmm0, %xmm3           /* t = alpha * A[i][k] */
    movsd (%r15,%r12,8), %xmm4   /* A[j][k] */
    mulsd %xmm3, %xmm4           /* t * A[j][k] */
    addsd %xmm4, %xmm2
    inc  %r12
    jmp  ks_loop
ks_done:
    movsd %xmm2, (%r13,%r11,8)

row_next:
    add  %rdi, %r13              /* next C row */
    add  %rsi, %r14              /* next A row */
    inc  %r10
    jmp  row_loop

all_done:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size syrk, .-syrk

    .section .note.GNU-stack,"",@progbits
