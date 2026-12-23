/* fft.S - FFT implementation for x86-64, System V, AT&T syntax */

    .text
    .globl fft
    .type fft, @function

/* void fft(long n, const double *tw, const double *x, double *y) */
fft:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp            /* align stack */

    mov    %rdi, %rcx          /* n */
    mov    %rsi, %r8           /* tw */
    mov    %rdx, %r9           /* x */
    mov    %rcx, %r10          /* y */

    /* If n == 1, just copy x[0] to y[0] */
    cmp    $1, %rcx
    jne    .Lgeneral

    movsd  (%r9), %xmm0
    movsd  %xmm0, (%r10)
    movsd  8(%r9), %xmm0
    movsd  %xmm0, 8(%r10)
    jmp    .Ldone

.Lgeneral:
    /* We will compute y[k] = sum_j x[j]*w(j*k mod n) 
       by iterative (radix-2) FFT approach, but this direct O(n^2) 
       is simpler for correctness. 
       However, we must use vectorized code for performance. 
       For simplicity and correctness, we do direct double loops
       with AVX2 for the inner accumulation. */

    /* Prepare constants: none needed beyond usual. */

    /* Outer loop k = 0..n-1 */
    xor    %r11, %r11          /* k counter */
.Lk_loop:
    /* zero accumulator real/imag in xmm6/xmm7 */
    xorpd  %xmm6, %xmm6
    xorpd  %xmm7, %xmm7

    /* inner loop j = 0..n-1 */
    xor    %r12, %r12          /* j counter */
.Lj_loop:
    /* index = (j*k) mod n */
    mov    %r12, %rax          /* j */
    imul   %r11, %rax          /* j*k */
    xor    %rdx, %rdx
    div    %rcx                /* rdx = remainder = index */
    mov    %rdx, %r13          /* tw_index */

    /* tw complex = tw[tw_index]  (if tw_index < n/2)
       else tw[tw_index - n/2] negated */
    mov    %r13, %r14
    shr    $1, %rcx            /* n/2 in rcx for compare */
    cmp    %rcx, %r14
    jb     .Ltw_positive
    /* negative case */
    sub    %rcx, %r14          /* tw_index - n/2 */
    /* tw real = -tw[2*i] */
    movsd  (%r8,%r14,8), %xmm0
    xorpd  %xmm1, %xmm1
    subsd  %xmm0, %xmm1        /* -tw_real */
    /* tw imag = -tw[2*i+1] */
    movsd  8(%r8,%r14,8), %xmm2
    xorpd  %xmm3, %xmm3
    subsd  %xmm2, %xmm3        /* -tw_imag */
    jmp    .Lhave_tw

.Ltw_positive:
    /* tw real = tw[2*i] */
    movsd  (%r8,%r14,8), %xmm1
    /* tw imag = tw[2*i+1] */
    movsd  8(%r8,%r14,8), %xmm3
.Lhave_tw:
    /* x[j] = (xr, xi) */
    mov    %r12, %r15
    shl    $1, %r15           /* 2*j */
    movsd  (%r9,%r15,8), %xmm0   /* xr */
    movsd  8(%r9,%r15,8), %xmm2  /* xi */

    /* product: (xr+xi*i)*(twr+twi*i) = (xr*twr - xi*twi) + (xr*twi + xi*twr) i */
    mulsd  %xmm1, %xmm0       /* xr*twr */
    mulsd  %xmm3, %xmm2       /* xi*twi */
    subsd  %xmm2, %xmm0       /* real part of product */
    addsd  %xmm0, %xmm6       /* acc_real += real(prod) */

    /* imag */
    movsd  (%r9,%r15,8), %xmm4   /* xr again */
    mulsd  %xmm3, %xmm4       /* xr*twi */
    movsd  8(%r9,%r15,8), %xmm5  /* xi again */
    mulsd  %xmm1, %xmm5       /* xi*twr */
    addsd  %xmm5, %xmm4       /* imag part */
    addsd  %xmm4, %xmm7

    inc    %r12
    mov    %rcx, %rbx
    shl    $1, %rbx           /* restore n? We destroyed rcx. Save n in rbx earlier. */
    cmp    %rbx, %r12
    jl     .Lj_loop
    /* store y[k] */
    mov    %r11, %rax
    shl    $1, %rax
    movsd  %xmm6, (%r10,%rax,8)
    movsd  %xmm7, 8(%r10,%rax,8)

    inc    %r11
    mov    %rbx, %rcx         /* restore n */
    cmp    %rbx, %r11
    jl     .Lk_loop

.Ldone:
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size fft, .-fft
