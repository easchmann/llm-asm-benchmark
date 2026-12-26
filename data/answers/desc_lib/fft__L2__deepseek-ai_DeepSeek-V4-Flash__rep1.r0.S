/* fft.S - iterative radix-2 FFT for interleaved complex doubles */
    .text
    .globl  fft
    .type   fft, @function

/* 
   void fft(long n, const double *tw, const double *x, double *y)
   rdi = n, rsi = tw, rdx = x, rcx = y
*/
fft:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp            /* align stack */

    movq    %rdi, %r15          /* n */
    movq    %rsi, %r14          /* tw pointer */
    movq    %rdx, %r13          /* x pointer */
    movq    %rcx, %r12          /* y pointer */

    /* Handle n == 1: simply copy x[0] to y[0] */
    cmpq    $1, %r15
    jne     .Lfft_start
    movsd   (%r13), %xmm0
    movsd   8(%r13), %xmm1
    movsd   %xmm0, (%r12)
    movsd   %xmm1, 8(%r12)
    jmp     .Lfft_end

.Lfft_start:
    /* Step 1: bit-reversal permutation */
    movq    %r15, %rax
    shrq    $1, %rax            /* j = n/2 */
    xorl    %ebx, %ebx          /* i = 0 */
.Lbit_rev_loop:
    cmpq    %r15, %rbx
    jge     .Lbit_rev_done

    /* if i < j swap x[i] and x[j] */
    cmpq    %rbx, %rax
    jge     .Lno_swap
    /* swap complex values at indices i and j */
    movq    %rbx, %rcx
    shlq    $4, %rcx            /* offset = i*16 */
    movq    %rax, %rdx
    shlq    $4, %rdx            /* offset = j*16 */
    movupd  (%r13,%rcx), %xmm0
    movupd  (%r13,%rdx), %xmm1
    movupd  %xmm1, (%r13,%rcx)
    movupd  %xmm0, (%r13,%rdx)
.Lno_swap:

    /* k = n/2 */
    movq    %r15, %rdx
    shrq    $1, %rdx
.Lbit_rev_inner:
    cmpq    %rdx, %rax
    jl      .Lbit_rev_skip
    subq    %rdx, %rax
    shrq    $1, %rdx
    jmp     .Lbit_rev_inner
.Lbit_rev_skip:
    addq    %rdx, %rax
    incq    %rbx
    jmp     .Lbit_rev_loop
.Lbit_rev_done:

    /* Step 2: iterative FFT butterflies */
    movq    $2, %rbp            /* len = 2 */
.Llen_loop:
    cmpq    %r15, %rbp
    jg      .Lfft_done

    /* half_len = len/2 */
    movq    %rbp, %r8
    shrq    $1, %r8

    /* step = (n / len) */
    movq    %r15, %rax
    xorq    %rdx, %rdx
    divq    %rbp
    movq    %rax, %r9           /* step */

    /* for start = 0; start < n; start += len */
    xorl    %r10d, %r10d
.Lstart_loop:
    cmpq    %r15, %r10
    jge     .Llen_next

    /* twiddle index = 0 */
    xorl    %r11d, %r11d

    /* for j = 0; j < half_len; j++ */
    xorl    %ebx, %ebx
.Lbutterfly_loop:
    cmpq    %r8, %rbx
    jge     .Lstart_next

    /* base = (start + j) * 2 elements */
    movq    %r10, %rax
    addq    %rbx, %rax
    shlq    $4, %rax            /* offset in bytes */

    /* load x[start+j] */
    movupd  (%r13,%rax), %xmm0
    /* load x[start+j+half_len] */
    movq    %rax, %rcx
    addq    %r8, %rbx
    shlq    $4, %rbx
    addq    %rbx, %rcx
    movupd  (%r13,%rcx), %xmm1

    /* twiddle factor t = tw[tw_index] */
    /* tw_index = j * step */
    movq    %rbx, %rdx
    shrq    $4, %rbx            /* back to j */
    imulq   %r9, %rbx           /* j*step */
    shlq    $4, %rbx
    movupd  (%r14,%rbx), %xmm2  /* twiddle t */

    /* product = t * x[start+j+half_len] */
    /* complex multiply: (a+ib)(c+id) = (ac - bd) + i(ad+bc) */
    movapd  %xmm1, %xmm3
    movapd  %xmm2, %xmm4
    mulpd   %xmm1, %xmm4        /* a*c, b*d */
    movapd  %xmm2, %xmm5
    shufpd  $1, %xmm1, %xmm5    /* b, a */
    mulpd   %xmm5, %xmm1        /* b*c, a*d */
    /* now xmm1 = (b*c, a*d), xmm4 = (a*c, b*d) */
    movapd  %xmm4, %xmm6
    subpd   %xmm1, %xmm6        /* real = ac - bd */
    movapd  %xmm4, %xmm7
    addpd   %xmm1, %xmm7        /* imag = ad + bc (bad alignment) */
    /* fix imag: swap second pair */
    movapd  %xmm1, %xmm1
    shufpd  $1, %xmm1, %xmm1    /* swap to get correct */
    /* correct approach: */
    movapd  %xmm4, %xmm6
    mulpd   %xmm2, %xmm3        /* forward reference */
    /* Let's redo the multiplication cleanly */
    movapd  %xmm1, %xmm3        /* load right side again */
    movapd  %xmm2, %xmm4
    mulpd   %xmm3, %xmm4        /* real * real, imag * imag */
    movapd  %xmm2, %xmm5
    shufpd  $1, %xmm3, %xmm5    /* (imag, real) */
    mulpd   %xmm5, %xmm3        /* real*imag, imag*real */
    movapd  %xmm4, %xmm6
    subpd   %xmm3, %xmm6        /* real part = ac-bd */
    movapd  %xmm4, %xmm7
    addpd   %xmm3, %xmm7        /* imag part = ad+bc */

    /* butterfly: x[start+j] += t*x[start+j+half_len], 
                 x[start+j+half_len] = x[start+j] - same product */
    movapd  %xmm6, %xmm3
    movapd  %xmm7, %xmm4
    /* write result to temp */
    movapd  %xmm0, %xmm5
    addpd   %xmm3, %xmm5        /* real sum */
    movapd  %xmm0, %xmm6
    addpd   %xmm4, %xmm6        /* imag sum */
    movupd  %xmm5, (%r13,%rax)
    movupd  %xmm6, 8(%r13,%rax)

    movapd  %xmm0, %xmm5
    subpd   %xmm3, %xmm5        /* real diff */
    movapd  %xmm0, %xmm6
    subpd   %xmm4, %xmm6        /* imag diff */
    movupd  %xmm5, (%r13,%rcx)
    movupd  %xmm6, 8(%r13,%rcx)

    /* advance j */
    incq    %rbx
    jmp     .Lbutterfly_loop

.Lstart_next:
    addq    %rbp, %r10
    jmp     .Lstart_loop

.Llen_next:
    shlq    $1, %rbp
    jmp     .Llen_loop

.Lfft_done:
    /* Copy result from x to y (in-place if desired) */
    movq    %r15, %rax
    shlq    $4, %rax
    movq    %r13, %rsi
    movq    %r12, %rdi
    rep movsb

.Lfft_end:
    addq    $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   fft, .-fft
