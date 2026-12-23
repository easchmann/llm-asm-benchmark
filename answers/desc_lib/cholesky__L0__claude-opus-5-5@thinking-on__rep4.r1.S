    .text
    .globl  cholesky
    .type   cholesky, @function
/* long cholesky(long n, double *A)
 *   rdi = n, rsi = A
 */
cholesky:
    movq    %rdi, %rdx
    shlq    $3, %rdx                /* rdx = row stride in bytes (n*8) */
    xorq    %r8, %r8                /* j = 0 */
    movq    %rsi, %r9               /* r9 = &A[j*n] */

.Lj_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    /* d = A[j*n + j] - sum_k A[j*n+k]^2 */
    movsd   (%r9,%r8,8), %xmm0
    xorq    %rcx, %rcx
.Lk1_loop:
    cmpq    %r8, %rcx
    jge     .Lk1_end
    movsd   (%r9,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk1_loop
.Lk1_end:

    /* return j + 1 unless d > 0.0 (NaN also fails) */
    xorpd   %xmm2, %xmm2
    ucomisd %xmm2, %xmm0
    ja      .Lpositive
    leaq    1(%r8), %rax
    ret

.Lpositive:
    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r9,%r8,8)

    leaq    1(%r8), %r10            /* i = j + 1 */
    leaq    (%r9,%rdx), %r11        /* r11 = &A[i*n] */
.Li_loop:
    cmpq    %rdi, %r10
    jge     .Li_end

    movsd   (%r11,%r8,8), %xmm1     /* s = A[i*n + j] */
    xorq    %rcx, %rcx
.Lk2_loop:
    cmpq    %r8, %rcx
    jge     .Lk2_end
    movsd   (%r11,%rcx,8), %xmm3
    mulsd   (%r9,%rcx,8), %xmm3
    subsd   %xmm3, %xmm1
    incq    %rcx
    jmp     .Lk2_loop
.Lk2_end:
    divsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11,%r8,8)

    incq    %r10
    addq    %rdx, %r11
    jmp     .Li_loop

.Li_end:
    incq    %r8
    addq    %rdx, %r9
    jmp     .Lj_loop

.Ldone:
    xorl    %eax, %eax
    ret
    .size   cholesky, .-cholesky

    .section .note.GNU-stack,"",@progbits
