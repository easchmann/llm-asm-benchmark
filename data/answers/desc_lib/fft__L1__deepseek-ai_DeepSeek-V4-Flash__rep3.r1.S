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
    mov    %rcx, %r10          /* y - wait, we need to keep this */

    /* Save original n since we'll modify rcx */
    mov    %rdi, %r13          /* r13 = n */

    /* If n == 1, just copy x[0] to y[0] */
    cmp    $1, %r13
    jne    .Lgeneral

    movsd  (%r9), %xmm0
    movsd  %xmm0, (%r10)
    movsd  8(%r9), %xmm0
    movsd  %xmm0, 8(%r10)
    jmp    .Ldone

.Lgeneral:
    /* Iterative radix-2 FFT implementation using bit-reversal */
    
    /* Step 1: Bit-reversal permutation of x into y */
    /* For k from 0 to n-1, y[k] = x[bit_reverse(k)] */
    xor    %r11, %r11          /* k = 0 */
.Lbit_reverse:
    /* Compute bit-reversed index */
    mov    %r11, %rax          /* k */
    mov    %r13, %rcx          /* n */
    shr    $1, %rcx            /* n/2 */
    xor    %rdx, %rdx          /* reversed = 0 */
.Lrev_loop:
    test   %rax, $1
    jz     .Lrev_even
    or     %rcx, %rdx          /* set bit */
.Lrev_even:
    shr    $1, %rax
    shr    $1, %rcx
    test   %rcx, %rcx
    jnz    .Lrev_loop
    
    /* y[k] = x[reversed] */
    mov    %r11, %rax
    shl    $1, %rax            /* 2*k */
    mov    %rdx, %rcx
    shl    $1, %rcx            /* 2*reversed */
    movsd  (%r9,%rcx,8), %xmm0
    movsd  %xmm0, (%r10,%rax,8)
    movsd  8(%r9,%rcx,8), %xmm0
    movsd  %xmm0, 8(%r10,%rax,8)
    
    inc    %r11
    cmp    %r11, %r13
    jne    .Lbit_reverse

    /* Step 2: Butterfly operations */
    /* For len = 2, 4, 8, ..., n */
    mov    $2, %r14            /* len = 2 */
.Llen_loop:
    /* stride = len/2 */
    mov    %r14, %r15
    shr    $1, %r15            /* r15 = stride = len/2 */
    
    /* For start = 0 to n-1 step len */
    xor    %r11, %r11          /* start = 0 */
.Lstart_loop:
    /* For j = 0 to stride-1 */
    xor    %r12, %r12          /* j = 0 */
.Lj_loop:
    /* Compute indices */
    mov    %r11, %rax          /* start */
    add    %r12, %rax          /* start + j */
    mov    %rax, %rbx          /* index1 = start + j */
    add    %r15, %rbx          /* index2 = start + j + stride */
    
    /* Compute twiddle factor index: j * (n/len) */
    mov    %r12, %rax          /* j */
    mov    %r13, %rcx          /* n */
    xor    %rdx, %rdx
    div    %r14                /* rdx = j * n / len (integer division) */
    /* Actually we need j * (n/len), not (j*n)/len which may overflow */
    /* Let's compute n/len first */
    mov    %r13, %rax
    xor    %rdx, %rdx
    div    %r14                /* rax = n/len, rdx = 0 */
    imul   %r12, %rax          /* j * (n/len) = twiddle index */
    mov    %rax, %rcx          /* tw_index */
    
    /* Load twiddle factor from tw */
    /* If tw_index < n/2, use tw[tw_index] directly */
    mov    %r13, %rax
    shr    $1, %rax            /* n/2 */
    cmp    %rax, %rcx
    jge    .Ltw_neg
    /* Positive case */
    mov    %rcx, %rax
    shl    $1, %rax            /* 2*tw_index */
    movsd  (%r8,%rax,8), %xmm0   /* tw_real */
    movsd  8(%r8,%rax,8), %xmm1  /* tw_imag */
    jmp    .Lhave_tw
.Ltw_neg:
    /* Negative case: use -tw[tw_index - n/2] */
    sub    %rax, %rcx          /* tw_index - n/2 */
    mov    %rcx, %rax
    shl    $1, %rax
    movsd  (%r8,%rax,8), %xmm0
    xorpd  %xmm2, %xmm2
    subsd  %xmm0, %xmm2        /* -tw_real */
    movsd  8(%r8,%rax,8), %xmm1
    xorpd  %xmm3, %xmm3
    subsd  %xmm1, %xmm3        /* -tw_imag */
    mov    %xmm2, %xmm0
    mov    %xmm3, %xmm1
.Lhave_tw:
    
    /* Load y[index1] = (a, b) */
    mov    %rbx, %rax
    sub    %r15, %rax          /* index1 = index2 - stride */
    shl    $1, %rax            /* 2*index1 */
    movsd  (%r10,%rax,8), %xmm2   /* a_real */
    movsd  8(%r10,%rax,8), %xmm3  /* a_imag */
    
    /* Load y[index2] = (c, d) */
    mov    %rbx, %rax
    shl    $1, %rax            /* 2*index2 */
    movsd  (%r10,%rax,8), %xmm4   /* c_real */
    movsd  8(%r10,%rax,8), %xmm5  /* c_imag */
    
    /* Compute product: (c+di) * (tw_real + tw_imag*i) */
    /* real = c*tw_real - d*tw_imag */
    movapd %xmm4, %xmm6
    mulsd  %xmm0, %xmm6        /* c*tw_real */
    movapd %xmm5, %xmm7
    mulsd  %xmm1, %xmm7        /* d*tw_imag */
    subsd  %xmm7, %xmm6        /* real part */
    
    /* imag = c*tw_imag + d*tw_real */
    movapd %xmm4, %xmm7
    mulsd  %xmm1, %xmm7        /* c*tw_imag */
    movapd %xmm5, %xmm0
    mulsd  %xmm0, %xmm1        /* d*tw_real */
    addsd  %xmm1, %xmm7        /* imag part */
    
    /* Store product in xmm6 (real), xmm7 (imag) */
    
    /* y[index1] = a + product */
    /* y[index2] = a - product */
    mov    %rbx, %rax
    sub    %r15, %rax          /* index1 */
    shl    $1, %rax
    movapd %xmm2, %xmm0
    addsd  %xmm6, %xmm0        /* a_real + p_real */
    movsd  %xmm0, (%r10,%rax,8)
    movapd %xmm3, %xmm0
    addsd  %xmm7, %xmm0        /* a_imag + p_imag */
    movsd  %xmm0, 8(%r10,%rax,8)
    
    mov    %rbx, %rax
    shl    $1, %rax            /* index2 */
    movapd %xmm2, %xmm0
    subsd  %xmm6, %xmm0        /* a_real - p_real */
    movsd  %xmm0, (%r10,%rax,8)
    movapd %xmm3, %xmm0
    subsd  %xmm7, %xmm0        /* a_imag - p_imag */
    movsd  %xmm0, 8(%r10,%rax,8)
    
    inc    %r12
    cmp    %r12, %r15
    jne    .Lj_loop
    
    /* next start */
    mov    %r11, %rax
    add    %r14, %rax
    mov    %rax, %r11
    cmp    %r11, %r13
    jg     .Lstart_loop
    
    /* next len */
    shl    $1, %r14
    cmp    %r14, %r13
    jle    .Ldone
    jmp    .Llen_loop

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
