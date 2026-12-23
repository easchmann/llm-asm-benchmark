/* x86-64 assembly implementation of FFT using Cooley-Tukey algorithm */
/* void fft(long n, const double *tw, const double *x, double *y) */

.text
.globl fft
.type fft, @function

fft:
    /* rdi = n, rsi = tw, rdx = x, rcx = y */
    
    /* Base case: n == 1 */
    cmp $1, %rdi
    jne fft_recurse
    
    /* For n=1, y[0] = x[0], y[1] = x[1] */
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    ret

fft_recurse:
    /* Save callee-saved registers and allocate space */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $40, %rsp
    
    /* rdi = n, rsi = tw, rdx = x, rcx = y */
    mov %rdi, %r12        /* r12 = n */
    mov %rsi, %r13        /* r13 = tw */
    mov %rdx, %r14        /* r14 = x */
    mov %rcx, %r15        /* r15 = y */
    
    /* n/2 */
    mov %r12, %rax
    shr $1, %rax
    mov %rax, %rbx        /* rbx = n/2 */
    
    /* Call fft(n/2, tw, x, y) - even indexed */
    mov %rax, %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    mov %r15, %rcx
    call fft
    
    /* Call fft(n/2, tw, x+n, y+n) - odd indexed */
    mov %rbx, %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    mov %r12, %rax
    shl $3, %rax          /* n * 8 (n doubles) */
    add %rax, %rdx        /* x + n */
    mov %r15, %rcx
    add %rax, %rcx        /* y + n */
    call fft
    
    /* Compute n*8 offset once */
    mov %r12, %r9
    shl $3, %r9           /* r9 = n * 8 */
    
    /* Combine results using twiddle factors */
    xor %r8, %r8          /* r8 = k (loop counter) */
    
combine_loop:
    cmp %rbx, %r8
    jge combine_done
    
    /* Compute offsets */
    mov %r8, %rax
    shl $3, %rax          /* k * 8 (index in doubles) */
    
    /* Load y_even[k] = y[2*k] + i*y[2*k+1] */
    movsd (%r15,%rax), %xmm0
    movsd 8(%r15,%rax), %xmm1
    
    /* Load y_odd[k] = y[n+2*k] + i*y[n+2*k+1] */
    mov %r15, %rcx
    add %r9, %rcx         /* rcx = y + n*8 */
    movsd (%rcx,%rax), %xmm2
    movsd 8(%rcx,%rax), %xmm3
    
    /* Load twiddle factor tw[k] = tw[2*k] + i*tw[2*k+1] */
    movsd (%r13,%rax), %xmm4
    movsd 8(%r13,%rax), %xmm5
    
    /* Multiply y_odd[k] * tw[k] */
    /* (a+bi)(c+di) = (ac-bd) + (ad+bc)i */
    movsd %xmm2, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm4, %xmm6   /* real: a*c */
    mulsd %xmm5, %xmm7   /* imaginary: b*d */
    movsd %xmm2, %xmm8
    movsd %xmm3, %xmm9
    mulsd %xmm5, %xmm8   /* a*d */
    mulsd %xmm4, %xmm9   /* b*c */
    subsd %xmm7, %xmm6   /* real = ac - bd */
    addsd %xmm9, %xmm8   /* imag = ad + bc */
    
    /* y[k] = y_even[k] + product */
    movapd %xmm0, %xmm2
    movapd %xmm1, %xmm3
    addsd %xmm6, %xmm2
    addsd %xmm8, %xmm3
    
    /* Store y[k] */
    movsd %xmm2, (%r15,%rax)
    movsd %xmm3, 8(%r15,%rax)
    
    /* y[k+n/2] = y_even[k] - product */
    subsd %xmm6, %xmm0
    subsd %xmm8, %xmm1
    
    /* Store y[k+n/2] */
    mov %r15, %rcx
    add %r9, %rcx
    movsd %xmm0, (%rcx,%rax)
    movsd %xmm1, 8(%rcx,%rax)
    
    inc %r8
    jmp combine_loop
    
combine_done:
    add $40, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
