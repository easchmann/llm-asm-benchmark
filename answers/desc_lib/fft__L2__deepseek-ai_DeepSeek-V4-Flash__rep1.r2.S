    .text
    .globl  fft
    .type   fft, @function

/*
   void fft(long n, const double *tw, const double *x, double *y)
   rdi = n, rsi = tw, rdx = x, rcx = y
   
   Iterative radix-2 FFT with bit-reversal permutation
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

    /* Handle n == 1: copy x[0] to y[0] */
    cmpq    $1, %r15
    jne     .Lfft_start
    movsd   (%r13), %xmm0
    movsd   8(%r13), %xmm1
    movsd   %xmm0, (%r12)
    movsd   %xmm1, 8(%r12)
    jmp     .Lfft_end

.Lfft_start:
    /* Step 1: Bit-reversal permutation using iterative method */
    /* For each i from 0 to n-1, swap x[i] and x[rev(i)] if i < rev(i) */
    
    /* Precompute bit-reversal by iterating */
    xorl    %eax, %eax          /* i = 0 */
    
.Lbit_rev_outer:
    cmpq    %r15, %rax
    jge     .Lbit_rev_done
    
    /* Compute bit-reversed index of i */
    movq    %rax, %rbx          /* copy i */
    xorl    %ecx, %ecx          /* rev = 0 */
    movq    %r15, %rdx
    shrq    $1, %rdx            /* n/2 */
    
.Lbit_rev_inner:
    testq   %rdx, %rdx
    jz      .Lbit_rev_check
    
    /* Shift rev left, add lowest bit of i */
    movq    %rbx, %r8
    andq    $1, %r8
    shlq    $1, %rcx
    orq     %r8, %rcx
    shrq    $1, %rbx
    shrq    $1, %rdx
    jmp     .Lbit_rev_inner
    
.Lbit_rev_check:
    /* Copy x[i] to y[rev(i)] initially, all elements */
    movq    %rax, %rdx
    shlq    $4, %rdx            /* i * 16 bytes */
    movq    %rcx, %r8
    shlq    $4, %r8             /* rev * 16 bytes */
    movupd  (%r13,%rdx), %xmm0
    movupd  %xmm0, (%r12,%r8)
    
    incq    %rax
    jmp     .Lbit_rev_outer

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
    movupd  (%r12,%rax), %xmm0  /* xmm0 = (real, imag) of y[start+j] */
    
    /* Compute index for y[start+j+half_len] */
    movq    %r10, %rcx
    addq    %r11, %rcx
    addq    %r8, %rcx           /* start + j + half_len */
    shlq    $4, %rcx            /* byte offset */
    
    /* Load y[start+j+half_len] */
    movupd  (%r12,%rcx), %xmm1  /* xmm1 = (c, d) of y[start+j+half_len] */
    
    /* Get twiddle factor: tw[j*step] */
    movq    %r11, %rdx
    imulq   %r9, %rdx           /* j * step */
    shlq    $4, %rdx            /* byte offset */
    movupd  (%r14,%rdx), %xmm2  /* xmm2 = (wr, wi) twiddle */
    
    /* Complex multiply: (wr + wi*i) * (c + d*i)
       Result = (wr*c - wi*d) + (wr*d + wi*c)i */
    
    /* Compute wr*c and wi*d */
    movapd  %xmm2, %xmm3        /* xmm3 = (wr, wi) */
    mulpd   %xmm1, %xmm3        /* xmm3 = (wr*c, wi*d) */
    
    /* Compute wr*d and wi*c */
    movapd  %xmm2, %xmm4        /* xmm4 = (wr, wi) */
    shufpd  $1, %xmm4, %xmm5    /* xmm5 = (wi, wr) */
    mulpd   %xmm1, %xmm5        /* xmm5 = (wi*c, wr*d) */
    
    /* Now we have:
       xmm3 = (wr*c, wi*d)
       xmm5 = (wi*c, wr*d) */
    
    /* Real part = wr*c - wi*d */
    movapd  %xmm3, %xmm6
    subpd   %xmm5, %xmm6        /* xmm6 = (wr*c - wi*c, wi*d - wr*d) */
    
    /* Imag part = wr*d + wi*c */
    movapd  %xmm3, %xmm7
    movapd  %xmm5, %xmm8
    shufpd  $1, %xmm8, %xmm8    /* xmm8 = (wr*d, wi*c) */
    addpd   %xmm8, %xmm7        /* xmm7 = (wr*c + wr*d, wi*d + wi*c) */
    
    /* Now combine to get full complex product */
    /* Real product is in xmm6[0], imag product is in xmm7[1] */
    movapd  %xmm6, %xmm9
    unpcklpd %xmm9, %xmm9       /* duplicate xmm6[0] */
    movapd  %xmm7, %xmm10
    unpckhpd %xmm10, %xmm10     /* duplicate xmm7[1] */
    
    /* Combine: real in low, imag in high */
    movapd  %xmm9, %xmm11
    unpcklpd %xmm10, %xmm11     /* xmm11 = (real, imag) - full product */
    
    /* Butterfly:
       y[start+j] = y[start+j] + product
       y[start+j+half_len] = y[start+j] - product */
    
    movapd  %xmm0, %xmm12
    addpd   %xmm11, %xmm12
    movupd  %xmm12, (%r12,%rax)
    
    movapd  %xmm0, %xmm12
    subpd   %xmm11, %xmm12
    movupd  %xmm12, (%r12,%rcx)
    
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
