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
    /* Save callee-saved registers and allocate space for temporary arrays */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    
    /* rdi = n, rsi = tw, rdx = x, rcx = y */
    mov %rdi, %r12        /* r12 = n */
    mov %rsi, %r13        /* r13 = tw */
    mov %rdx, %r14        /* r14 = x */
    mov %rcx, %r15        /* r15 = y */
    
    /* n/2 */
    mov %r12, %rax
    shr $1, %rax
    mov %rax, %rbx        /* rbx = n/2 */
    
    /* Allocate temporary space: 2*n doubles (4*n bytes for even, 4*n bytes for odd) */
    mov %r12, %rax
    shl $4, %rax          /* n * 16 bytes for two arrays */
    sub %rax, %rsp
    mov %rsp, %rbp        /* rbp = base of temp space */
    
    /* Copy even-indexed elements to temporary array */
    /* temp_even[k] = x[2*k] for k = 0 to n/2-1 */
    xor %r8, %r8          /* k counter */
    
copy_even:
    cmp %rbx, %r8
    jge copy_even_done
    
    mov %r8, %rax
    shl $3, %rax          /* k * 8 */
    
    mov %r8, %r9
    shl $4, %r9           /* k * 16 (two doubles in array) */
    
    /* Load x[2*k] and x[2*k+1] */
    movsd (%r14,%rax,2), %xmm0      /* x[2*k] */
    movsd 8(%r14,%rax,2), %xmm1     /* x[2*k+1] */
    
    /* Store in temp_even */
    movsd %xmm0, (%rbp,%r9)
    movsd %xmm1, 8(%rbp,%r9)
    
    inc %r8
    jmp copy_even
    
copy_even_done:
    /* Copy odd-indexed elements to temporary array */
    /* temp_odd[k] = x[2*k+1] for k = 0 to n/2-1 */
    xor %r8, %r8
    mov %rbx, %rax
    shl $4, %rax          /* offset to odd array = n/2 * 16 */
    
copy_odd:
    cmp %rbx, %r8
    jge copy_odd_done
    
    mov %r8, %r9
    shl $3, %r9           /* k * 8 */
    
    /* Index into original x: 2*k+1 doubled */
    mov %r8, %r10
    shl $4, %r10
    add $8, %r10          /* offset for odd part */
    
    /* Load x[2*k+1] and x[2*k+2] - wait, we want real and imag of x[2k+1] */
    movsd (%r14,%r9,2), %xmm0       /* Load at position 2*k*8 for the pair */
    movsd 8(%r14,%r9,2), %xmm1
    
    /* Actually we want x[2*(k+1/2)] which is x[2k+1] and x[2k+2]... */
    /* Let me reconsider: x[2k+1] is index 2k+1, and we want the complex number at that position */
    /* So we need x[2*(2k+1)] and x[2*(2k+1)+1] = x[4k+2] and x[4k+3] */
    
    /* Actually simpler: for odd part, we want elements starting at index 1, 3, 5, ...*/
    mov %r8, %r10
    lea (%r10, %r10), %r10           /* r10 = 2*k */
    inc %r10                         /* r10 = 2*k+1 (index in doubles) */
    shl $3, %r10                     /* r10 = (2*k+1)*8 bytes */
    
    movsd (%r14,%r10), %xmm0         /* x[2k+1].real */
    movsd 8(%r14,%r10), %xmm1        /* x[2k+1].imag */
    
    movsd %xmm0, (%rbp,%rax,%r9)
    movsd %xmm1, 8(%rbp,%rax,%r9)
    
    inc %r8
    jmp copy_odd
    
copy_odd_done:
    /* Call fft(n/2, tw, temp_even, y) */
    mov %rbx, %rdi
    mov %r13, %rsi
    mov %rbp, %rdx
    mov %r15, %rcx
    call fft
    
    /* Call fft(n/2, tw, temp_odd, y+n) */
    mov %rbx, %rdi
    mov %r13, %rsi
    mov %rbp, %rdx
    mov %rbx, %rax
    shl $4, %rax              /* n/2 * 16 bytes */
    add %rax, %rdx
    mov %r15, %rcx
    mov %rbx, %rax
    shl $3, %rax              /* n/2 * 8 bytes (in doubles) */
    add %rax, %rcx
    call fft
    
    /* Combine results */
    xor %r8, %r8              /* k counter */
    
combine_loop:
    cmp %rbx, %r8
    jge combine_done
    
    mov %r8, %rax
    shl $3, %rax              /* k * 8 bytes */
    
    /* Load y_even[k] from y[k] */
    movsd (%r15,%rax), %xmm0
    movsd 8(%r15,%rax), %xmm1
    
    /* Load y_odd[k] from y[n/2 + k] */
    mov %r15, %rcx
    mov %rbx, %r9
    shl $3, %r9
    add %r9, %rcx
    movsd (%rcx,%rax), %xmm2
    movsd 8(%rcx,%rax), %xmm3
    
    /* Load twiddle factor tw[k] */
    movsd (%r13,%rax), %xmm4
    movsd 8(%r13,%rax), %xmm5
    
    /* Multiply y_odd[k] * tw[k] */
    /* (a+bi)(c+di) = (ac-bd) + (ad+bc)i */
    movapd %xmm2, %xmm6
    movapd %xmm3, %xmm7
    mulsd %xmm4, %xmm6       /* a*c */
    mulsd %xmm5, %xmm7       /* b*d */
    movapd %xmm2, %xmm8
    movapd %xmm3, %xmm9
    mulsd %xmm5, %xmm8       /* a*d */
    mulsd %xmm4, %xmm9       /* b*c */
    subsd %xmm7, %xmm6       /* real = ac - bd */
    addsd %xmm9, %xmm8       /* imag = ad + bc */
    
    /* y[k] = y_even[k] + product */
    movapd %xmm0, %xmm2
    movapd %xmm1, %xmm3
    addsd %xmm6, %xmm2
    addsd %xmm8, %xmm3
    movsd %xmm2, (%r15,%rax)
    movsd %xmm3, 8(%r15,%rax)
    
    /* y[k + n/2] = y_even[k] - product */
    subsd %xmm6, %xmm0
    subsd %xmm8, %xmm1
    mov %r15, %rcx
    mov %rbx, %r9
    shl $3, %r9
    add %r9, %rcx
    movsd %xmm0, (%rcx,%rax)
    movsd %xmm1, 8(%rcx,%rax)
    
    inc %r8
    jmp combine_loop
    
combine_done:
    mov %r12, %rax
    shl $4, %rax
    add %rax, %rsp
    
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
