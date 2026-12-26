/* FFT implementation in x86-64 assembly (GNU assembler, AT&T syntax).
 * Computes y_k = sum_{j=0}^{n-1} x_j * omega^{j*k} for k=0..n-1,
 * where omega = e^{-2πi/n}.
 * Arguments (System V AMD64 ABI):
 *   rdi: n (power of two, >=1)
 *   rsi: tw  (array of n doubles = n/2 complex twiddle factors, tw[m] = omega^m)
 *   rdx: x   (input, 2*n doubles, interleaved real/imag)
 *   rcx: y   (output, 2*n doubles, interleaved real/imag)
 * Uses SSE2 scalar double instructions. Callee-saved registers preserved. */

.section .text
.globl fft
.type fft, @function
fft:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments in callee-saved registers */
    movq    %rdi, %r12        /* n */
    movq    %rsi, %r13        /* tw */
    movq    %rdx, %r14        /* x */
    movq    %rcx, %r15        /* y */

    /* Compute log2(n) */
    movq    %r12, %rax
    bsrq    %rax, %rbp        /* %rbp = log2_n */

    /* ------------------------------------------------------------
     * Bit-reversal permutation: copy x to y in bit-reversed order.
     * Uses iterative bit-reversal without inner loop per element.
     * ------------------------------------------------------------ */
    xorq    %rbx, %rbx        /* j = 0 */
    xorq    %r10, %r10        /* rev = 0 */
bitrev_loop:
    cmpq    %rbx, %r12
    jge     bitrev_done

    /* Byte offsets: index * 16 (two doubles per complex number) */
    leaq    (%rbx,%rbx,1), %rax      /* j * 2 */
    salq    $3, %rax                 /* j * 16 */
    leaq    (%r10,%r10,1), %rdx      /* rev * 2 */
    salq    $3, %rdx                 /* rev * 16 */

    /* Load complex x[j] */
    movsd   (%r14,%rax), %xmm0       /* real */
    movsd   8(%r14,%rax), %xmm1      /* imag */

    /* Store to y[rev] */
    movsd   %xmm0, (%r15,%rdx)
    movsd   %xmm1, 8(%r15,%rdx)

    /* Compute next bit-reversed index (rev for j+1) */
    movq    %rbp, %rcx               /* bit counter = log2_n */
    movq    $1, %r8                  /* bit mask = 1 */
next_rev_bit:
    testq   %rcx, %rcx
    jz      next_rev_done
    testq   %rbx, %r8
    jz      flip_bit
    /* Carry: clear bit in rev */
    xorq    %r8, %r10
    salq    $1, %r8
    decq    %rcx
    jmp     next_rev_bit
flip_bit:
    /* No carry: set bit in rev, done */
    xorq    %r8, %r10
next_rev_done:

    incq    %rbx
    jmp     bitrev_loop
bitrev_done:

    /* ------------------------------------------------------------
     * Iterative Cooley-Tukey FFT (decimation-in-time) on y (in-place).
     * ------------------------------------------------------------ */
    movq    $1, %r10        /* stage = 1 */
stage_loop:
    cmpq    %r10, %rbp
    jl      stage_done      /* if stage > log2_n, done */

    /* butterfly_size = 1 << stage */
    movb    %r10b, %cl      /* stage in cl for shift */
    movq    $1, %rax
    salq    %cl, %rax
    movq    %rax, %r11      /* %r11 = butterfly_size */

    /* half_size = butterfly_size >> 1 */
    shrq    $1, %rax
    movq    %rax, %r8       /* %r8 = half_size */

    /* twiddle_step = n / butterfly_size */
    movq    %r12, %rax
    xorq    %rdx, %rdx
    divq    %r11
    movq    %rax, %r9       /* %r9 = twiddle_step */

    /* Loop over groups */
    xorq    %rbx, %rbx      /* group_start = 0 */
group_loop:
    cmpq    %rbx, %r12
    jge     group_done

    /* Loop over k = 0 .. half_size-1 */
    xorq    %rcx, %rcx      /* k = 0 */
k_loop:
    cmpq    %rcx, %r8
    jge     k_done

    /* i = group_start + k */
    leaq    (%rbx,%rcx), %rax
    /* j = i + half_size */
    leaq    (%rax,%r8), %rdx

    /* twiddle_index = k * twiddle_step */
    movq    %rcx, %rsi
    imulq   %r9, %rsi       /* %rsi = k * twiddle_step */
    leaq    (%rsi,%rsi,1), %rsi   /* *2 for double index */
    salq    $3, %rsi        /* byte offset = twiddle_index * 16 */

    /* Load twiddle factor (complex) */
    movsd   (%r13,%rsi), %xmm4    /* tw_real */
    movsd   8(%r13,%rsi), %xmm5   /* tw_imag */

    /* Load y[i] = u */
    leaq    (%rax,%rax,1), %rdi   /* i * 2 */
    salq    $3, %rdi              /* i * 16 */
    movsd   (%r15,%rdi), %xmm0    /* u_real */
    movsd   8(%r15,%rdi), %xmm1   /* u_imag */

    /* Load y[j] = v */
    leaq    (%rdx,%rdx,1), %rsi   /* j * 2 */
    salq    $3, %rsi              /* j * 16 */
    movsd   (%r15,%rsi), %xmm2    /* v_real */
    movsd   8(%r15,%rsi), %xmm3   /* v_imag */

    /* Complex multiply: v * twiddle -> v'
     * v'_real = v_real*tw_real - v_imag*tw_imag
     * v'_imag = v_real*tw_imag + v_imag*tw_real */
    movsd   %xmm2, %xmm6          /* v_real */
    movsd   %xmm3, %xmm7          /* v_imag */
    mulsd   %xmm4, %xmm6          /* v_real * tw_real */
    mulsd   %xmm5, %xmm7          /* v_imag * tw_imag */
    subsd   %xmm7, %xmm6          /* v'_real in xmm6 */
    mulsd   %xmm5, %xmm2          /* v_real * tw_imag */
    mulsd   %xmm4, %xmm3          /* v_imag * tw_real */
    addsd   %xmm3, %xmm2          /* v'_imag in xmm2 */

    /* Butterfly:
     * y[i] = u + v'
     * y[j] = u - v' */
    movsd   %xmm0, %xmm7          /* u_real */
    movsd   %xmm1, %xmm3          /* u_imag */
    addsd   %xmm6, %xmm7          /* u_real + v'_real */
    addsd   %xmm2, %xmm3          /* u_imag + v'_imag */
    subsd   %xmm6, %xmm0          /* u_real - v'_real */
    subsd   %xmm2, %xmm1          /* u_imag - v'_imag */

    /* Store results */
    movsd   %xmm7, (%r15,%rdi)    /* y[i]_real */
    movsd   %xmm3, 8(%r15,%rdi)   /* y[i]_imag */
    movsd   %xmm0, (%r15,%rsi)    /* y[j]_real */
    movsd   %xmm1, 8(%r15,%rsi)   /* y[j]_imag */

    incq    %rcx
    jmp     k_loop
k_done:

    /* Next group */
    addq    %r11, %rbx
    jmp     group_loop
group_done:

    incq    %r10
    jmp     stage_loop
stage_done:

    /* Restore callee-saved registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size fft, .-fft
