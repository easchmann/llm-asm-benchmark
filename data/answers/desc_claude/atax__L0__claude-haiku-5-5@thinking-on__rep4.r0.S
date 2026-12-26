/*
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * System V AMD64 arguments:
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Scalar SSE2, operation order identical to the reference C code.
 * Uses only caller-saved registers except r12, which is saved/restored.
 */

    .text
    .globl  atax
    .type   atax, @function

atax:
    push    %r12

    /* Zero y[0..n) */
    xorpd   %xmm0, %xmm0
    xor     %eax, %eax
.Lzero_y:
    cmp     %rsi, %rax
    jge     .Lzero_y_done
    movsd   %xmm0, (%r8,%rax,8)
    inc     %rax
    jmp     .Lzero_y
.Lzero_y_done:

    xor     %r10d, %r10d        /* i = 0                         */
    mov     %rdx, %r11          /* r11 = &A[i*n], row pointer    */
    mov     %rsi, %r12
    shl     $3, %r12            /* r12 = n * sizeof(double)      */

.Lrow:
    cmp     %rdi, %r10
    jge     .Ldone

    /* t = 0.0; t += A[i*n+j] * x[j] for j in [0,n) */
    xorpd   %xmm1, %xmm1
    xor     %eax, %eax
.Ldot:
    cmp     %rsi, %rax
    jge     .Ldot_done
    movsd   (%r11,%rax,8), %xmm2
    mulsd   (%rcx,%rax,8), %xmm2
    addsd   %xmm2, %xmm1
    inc     %rax
    jmp     .Ldot
.Ldot_done:

    movsd   %xmm1, (%r9,%r10,8)  /* tmp[i] = t */

    /* y[j] += A[i*n+j] * t for j in [0,n) */
    xor     %eax, %eax
.Lupd:
    cmp     %rsi, %rax
    jge     .Lupd_done
    movsd   (%r11,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2         /* xmm2 = A[i*n+j] * t           */
    addsd   (%r8,%rax,8), %xmm2  /* xmm2 += y[j]                  */
    movsd   %xmm2, (%r8,%rax,8)
    inc     %rax
    jmp     .Lupd
.Lupd_done:

    add     %r12, %r11           /* advance row pointer by n*8    */
    inc     %r10
    jmp     .Lrow

.Ldone:
    pop     %r12
    ret

    .size   atax, .-atax

    .section .note.GNU-stack,"",@progbits
