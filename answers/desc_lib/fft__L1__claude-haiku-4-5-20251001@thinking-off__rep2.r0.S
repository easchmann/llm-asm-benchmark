/* FFT implementation in x86-64 assembly
   void fft(long n, const double *tw, const double *x, double *y)
   rdi = n, rsi = tw, rdx = x, rcx = y
*/

.globl fft
.text
.align 16
fft:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp
    
    /* rdi = n, rsi = tw, rdx = x, rcx = y */
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = tw */
    mov %rdx, %r14           /* r14 = x */
    mov %rcx, %r15           /* r15 = y */
    
    /* Handle n = 1 case */
    cmp $1, %r12
    jne .Ln_gt_1
    
    /* n = 1: y[0] = x[0] */
    movsd (%r14), %xmm0
    movsd 8(%r14), %xmm1
    movsd %xmm0, (%r15)
    movsd %xmm1, 8(%r15)
    jmp .Ldone
    
.Ln_gt_1:
    /* For n > 1, we compute DFT directly
       y[k] = sum_{j=0}^{n-1} x[j] * w(j*k mod n)
       where w(m) = tw[m] for m < n/2, and -tw[m-n/2] for m >= n/2
    */
    
    xor %r8, %r8             /* r8 = k, output index */
    
.Lk_loop:
    cmp %r12, %r8
    jge .Ldone
    
    /* Initialize accumulator for y[k] */
    xorpd %xmm0, %xmm0      /* real part */
    xorpd %xmm1, %xmm1      /* imag part */
    
    xor %r9, %r9             /* r9 = j, input index */
    
.Lj_loop:
    cmp %r12, %r9
    jge .Lk_next
    
    /* Compute m = (j * k) mod n */
    mov %r9, %rax
    imul %r8, %rax
    xor %rdx, %rdx
    mov %r12, %rbx
    div %rbx                 /* rax = (j*k) / n, rdx = (j*k) mod n */
    mov %rdx, %r10           /* r10 = m */
    
    /* Load x[j]: real at 2*j, imag at 2*j+1 */
    mov %r9, %rax
    shl $4, %rax             /* multiply by 16 (2 doubles) */
    movsd (%r14, %rax), %xmm2    /* xmm2 = x[j].real */
    movsd 8(%r14, %rax), %xmm3   /* xmm3 = x[j].imag */
    
    /* Load w(m) */
    mov %r12, %rax
    shr $1, %rax             /* rax = n/2 */
    cmp %rax, %r10
    jl .Lw_first_half
    
    /* m >= n/2: w(m) = -tw[m - n/2] */
    sub %rax, %r10           /* r10 = m - n/2 */
    mov %r10, %rbx
    shl $4, %rbx             /* multiply by 16 */
    movsd (%r13, %rbx), %xmm4    /* xmm4 = tw[m-n/2].real */
    movsd 8(%r13, %rbx), %xmm5   /* xmm5 = tw[m-n/2].imag */
    xorpd %xmm6, %xmm6
    subsd %xmm4, %xmm6           /* xmm6 = -tw.real */
    xorpd %xmm7, %xmm7
    subsd %xmm5, %xmm7           /* xmm7 = -tw.imag */
    jmp .Lw_loaded
    
.Lw_first_half:
    /* m < n/2: w(m) = tw[m] */
    mov %r10, %rbx
    shl $4, %rbx             /* multiply by 16 */
    movsd (%r13, %rbx), %xmm6    /* xmm6 = tw[m].real */
    movsd 8(%r13, %rbx), %xmm7   /* xmm7 = tw[m].imag */
    
.Lw_loaded:
    /* xmm2 = x[j].real, xmm3 = x[j].imag */
    /* xmm6 = w.real, xmm7 = w.imag */
    /* Compute x[j] * w = (a + bi)(c + di) = (ac - bd) + (ad + bc)i */
    
    movsd %xmm2, %xmm4           /* xmm4 = a */
    movsd %xmm3, %xmm5           /* xmm5 = b */
    
    movsd %xmm6, %xmm8           /* xmm8 = c */
    movsd %xmm7, %xmm9           /* xmm9 = d */
    
    /* real: ac - bd */
    mulsd %xmm8, %xmm4           /* xmm4 = ac */
    movsd %xmm5, %xmm10
    mulsd %xmm9, %xmm10          /* xmm10 = bd */
    subsd %xmm10, %xmm4          /* xmm4 = ac - bd */
    
    /* imag: ad + bc */
    movsd %xmm2, %xmm10
    mulsd %xmm9, %xmm10          /* xmm10 = ad */
    movsd %xmm5, %xmm11
    mulsd %xmm8, %xmm11          /* xmm11 = bc */
    addsd %xmm11, %xmm10         /* xmm10 = ad + bc */
    
    /* Add to accumulator */
    addsd %xmm4, %xmm0           /* y.real += product.real */
    addsd %xmm10, %xmm1          /* y.imag += product.imag */
    
    inc %r9
    jmp .Lj_loop
    
.Lk_next:
    /* Store y[k] */
    mov %r8, %rax
    shl $4, %rax             /* multiply by 16 */
    movsd %xmm0, (%r15, %rax)    /* y[k].real */
    movsd %xmm1, 8(%r15, %rax)   /* y[k].imag */
    
    inc %r8
    jmp .Lk_loop
    
.Ldone:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
