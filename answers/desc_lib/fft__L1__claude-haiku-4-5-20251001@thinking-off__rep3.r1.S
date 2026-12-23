.globl fft

/*
 * void fft(long n, const double *tw, const double *x, double *y)
 * rdi = n
 * rsi = tw
 * rdx = x
 * rcx = y
 */

fft:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* rdi = n, rsi = tw, rdx = x, rcx = y */
    
    /* Handle n=1 case */
    cmp $1, %rdi
    je .Ln_is_1
    
    /* General case: n >= 2 */
    mov %rdi, %r12        /* r12 = n */
    mov %rsi, %r13        /* r13 = tw */
    mov %rdx, %r14        /* r14 = x */
    mov %rcx, %r15        /* r15 = y */
    
    xor %r8, %r8          /* r8 = k (output index) */
    
.Lk_loop:
    cmp %r12, %r8
    jge .Lk_done
    
    /* For each k, compute y[k] = sum over j of x[j] * w(j*k mod n) */
    pxor %xmm0, %xmm0     /* xmm0 = real accumulator */
    pxor %xmm1, %xmm1     /* xmm1 = imag accumulator */
    
    xor %r9, %r9          /* r9 = j */
    
.Lj_loop:
    cmp %r12, %r9
    jge .Lj_done
    
    /* Compute m = (j * k) mod n */
    mov %r9, %rax
    imul %r8, %rax
    xor %rdx, %rdx
    mov %r12, %rcx
    div %rcx              /* rdx = (j*k) mod n */
    mov %rdx, %r10        /* r10 = m */
    
    /* Load x[j] = x[2*j] + i*x[2*j+1] */
    mov %r9, %rax
    add %rax, %rax
    movsd (%r14,%rax,8), %xmm2    /* xmm2 = x[2*j] (real part) */
    movsd 8(%r14,%rax,8), %xmm3   /* xmm3 = x[2*j+1] (imag part) */
    
    /* Load w(m) */
    mov %r10, %rax
    mov %r12, %r11
    shr $1, %r11          /* r11 = n/2 */
    cmp %r11, %rax
    jl .Ltw_first_half
    
    /* m >= n/2: w(m) = -tw[m - n/2] */
    sub %r11, %rax
    add %rax, %rax
    movsd (%r13,%rax,8), %xmm4    /* xmm4 = tw[m-n/2].real */
    movsd 8(%r13,%rax,8), %xmm5   /* xmm5 = tw[m-n/2].imag */
    xorpd %xmm6, %xmm6
    xorpd %xmm7, %xmm7
    subsd %xmm4, %xmm6            /* xmm6 = -tw[m-n/2].real */
    subsd %xmm5, %xmm7            /* xmm7 = -tw[m-n/2].imag */
    movapd %xmm6, %xmm4
    movapd %xmm7, %xmm5
    jmp .Ltw_loaded
    
.Ltw_first_half:
    /* m < n/2: w(m) = tw[m] */
    add %rax, %rax
    movsd (%r13,%rax,8), %xmm4    /* xmm4 = tw[m].real */
    movsd 8(%r13,%rax,8), %xmm5   /* xmm5 = tw[m].imag */
    
.Ltw_loaded:
    /* Complex multiplication: (x_r + i*x_i) * (w_r + i*w_i) */
    /* = x_r*w_r - x_i*w_i + i*(x_r*w_i + x_i*w_r) */
    movapd %xmm2, %xmm6
    mulsd %xmm4, %xmm6            /* xmm6 = x_r * w_r */
    movapd %xmm3, %xmm7
    mulsd %xmm5, %xmm7            /* xmm7 = x_i * w_i */
    subsd %xmm7, %xmm6            /* xmm6 = x_r*w_r - x_i*w_i */
    
    movapd %xmm2, %xmm7
    mulsd %xmm5, %xmm7            /* xmm7 = x_r * w_i */
    movapd %xmm3, %xmm8
    mulsd %xmm4, %xmm8            /* xmm8 = x_i * w_r */
    addsd %xmm8, %xmm7            /* xmm7 = x_r*w_i + x_i*w_r */
    
    /* Add to accumulator */
    addsd %xmm6, %xmm0
    addsd %xmm7, %xmm1
    
    inc %r9
    jmp .Lj_loop
    
.Lj_done:
    /* Store y[k] */
    mov %r8, %rax
    add %rax, %rax
    movsd %xmm0, (%r15,%rax,8)    /* y[2*k] = real */
    movsd %xmm1, 8(%r15,%rax,8)   /* y[2*k+1] = imag */
    
    inc %r8
    jmp .Lk_loop
    
.Lk_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    
.Ln_is_1:
    /* n=1: y[0] = x[0] * 1 */
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
