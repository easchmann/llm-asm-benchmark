    .text
    .globl  fft
    .type   fft, @function

/*
   void fft(long n, const double *tw, const double *x, double *y)
   rdi = n, rsi = tw, rdx = x, rcx = y
   
   This is an iterative radix-2 FFT.
   Uses bit-reversal permutation and then butterfly operations.
*/
fft:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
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
    /* Step 1: Bit-reversal permutation of x, store result in y */
    xorl    %eax, %eax          /* i = 0 */
.Lbit_rev_loop:
    cmpq    %r15, %rax
    jge     .Lbit_rev_done
    
    /* Compute bit-reversed index */
    movq    %rax, %rbx
    xorl    %ecx, %ecx          /* j = 0 */
    movq    %r15, %rdx
    shrq    $1, %rdx            /* n/2 */
    
.Lbit_rev_inner:
    testq   %rdx, %rdx
    jz      .Lbit_rev_compute
    shrq    $1, %rdx
    movq    %rbx, %r8
    andq    $1, %r8
    shlq    $1, %rcx
    orq     %r8, %rcx
    shrq    $1, %rbx
    jmp     .Lbit_rev_inner
    
.Lbit_rev_compute:
    /* Copy x[i] to y[j] */
    movq    %rax, %rdx
    shlq    $4, %rdx            /* i * 16 */
    movq    %rcx, %r8
    shlq    $4, %r8             /* j * 16 */
    movupd  (%r13,%rdx), %xmm0
    movupd  %xmm0, (%r12,%r8)
    
    incq    %rax
    jmp     .Lbit_rev_loop

.Lbit_rev_done:
    /* Step 2: Iterative FFT butterflies */
    movq    $2, %rbp            /* len = 2 */
    
.Llen_loop:
    cmpq    %r15, %rbp
    jg      .Lfft_done
    
    /* half_len = len/2 */
    movq    %rbp, %r8
    shrq    $1, %r8
    
    /* step = n / len */
    movq    %r15, %rax
    xorq    %rdx, %rdx
    divq    %rbp
    movq    %rax, %r9           /* step */
    
    /* for start = 0; start < n; start += len */
    xorl    %r10d, %r10d
.Lstart_loop:
    cmpq    %r15, %r10
    jge     .Llen_next
    
    /* for j = 0; j < half_len; j++ */
    xorl    %r11d, %r11d
.Lbutterfly_loop:
    cmpq    %r8, %r11
    jge     .Lstart_next
    
    /* Compute indices */
    movq    %r10, %rax          /* start */
    addq    %r11, %rax          /* start + j */
    shlq    $4, %rax            /* byte offset for y[start+j] */
    
    /* Load y[start+j] */
    movupd  (%r12,%rax), %xmm0
    
    /* Compute index for y[start+j+half_len] */
    movq    %r10, %rcx
    addq    %r11, %rcx
    addq    %r8, %rcx           /* start + j + half_len */
    shlq    $4, %rcx            /* byte offset */
    
    /* Load y[start+j+half_len] */
    movupd  (%r12,%rcx), %xmm1
    
    /* Get twiddle factor: tw[j*step] */
    movq    %r11, %rdx
    imulq   %r9, %rdx           /* j * step */
    shlq    $4, %rdx            /* byte offset */
    movupd  (%r14,%rdx), %xmm2  /* twiddle = (wr, wi) */
    
    /* Complex multiply: t * y[start+j+half_len]
       (a+bi)(c+di) = (ac-bd) + (ad+bc)i
       where a = wr, b = wi, c = y_re, d = y_im */
    
    /* Rearrange for multiplication:
       xmm1 = (c, d) - value
       xmm2 = (a, b) - twiddle */
    
    /* Compute ac, bd */
    movapd  %xmm2, %xmm3
    mulpd   %xmm1, %xmm3        /* xmm3 = (a*c, b*d) */
    
    /* Compute ad, bc */
    movapd  %xmm2, %xmm4
    shufpd  $1, %xmm4, %xmm4    /* xmm4 = (b, a) */
    mulpd   %xmm1, %xmm4        /* xmm4 = (b*c, a*d) */
    
    /* Real part = ac - bd */
    movapd  %xmm3, %xmm5
    subpd   %xmm4, %xmm5        /* xmm5 = (ac-bd, bd-ad) */
    
    /* Imag part = ad + bc */
    movapd  %xmm3, %xmm6
    shufpd  $1, %xmm4, %xmm4    /* swap xmm4 -> (a*d, b*c) */
    addpd   %xmm4, %xmm6        /* xmm6 = (ac+ad, bd+bc) */
    
    /* Fix up the components:
       xmm5 = (real_product, garbage)
       xmm6 = (garbage, imag_product) */
    
    /* Real product is in xmm5[0] */
    /* Imag product is in xmm6[1] */
    movapd  %xmm5, %xmm7
    unpcklpd %xmm7, %xmm7       /* duplicate real product */
    movapd  %xmm6, %xmm8
    unpckhpd %xmm8, %xmm8       /* duplicate imag product */
    
    /* Now combine to get proper complex product */
    movapd  %xmm7, %xmm9
    unpcklpd %xmm8, %xmm9       /* xmm9 = (real, imag) - full product */
    
    /* Butterfly: 
       y[start+j] = y[start+j] + product
       y[start+j+half_len] = y[start+j] - product */
    
    movapd  %xmm0, %xmm10
    addpd   %xmm9, %xmm10
    movupd  %xmm10, (%r12,%rax)
    
    movapd  %xmm0, %xmm10
    subpd   %xmm9, %xmm10
    movupd  %xmm10, (%r12,%rcx)
    
    incq    %r11
    jmp     .Lbutterfly_loop
    
.Lstart_next:
    addq    %rbp, %r10
    jmp     .Lstart_loop
    
.Llen_next:
    shlq    $1, %rbp
    jmp     .Llen_loop

.Lfft_done:
    /* Result is already in y from bit-reversal and butterflies */
    
.Lfft_end:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   fft, .-fft
