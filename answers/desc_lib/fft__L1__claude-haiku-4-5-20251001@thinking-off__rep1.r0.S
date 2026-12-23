.globl fft
fft:
    /* rdi = n, rsi = tw, rdx = x, rcx = y */
    
    /* Handle n == 1 case */
    cmp $1, %rdi
    je .L_n_eq_1
    
    /* General case: n > 1 */
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          /* r12 = n */
    mov %rsi, %r13          /* r13 = tw */
    mov %rdx, %r14          /* r14 = x */
    mov %rcx, %r15          /* r15 = y */
    
    /* Allocate space for temporary arrays if needed */
    /* We'll do a simple O(n^2) DFT: y[k] = sum_{j=0}^{n-1} x[j] * w(j*k mod n) */
    
    xor %rbx, %rbx          /* rbx = k (output index) */
.L_k_loop:
    cmp %r12, %rbx
    jge .L_k_loop_end
    
    /* Initialize y[k] to 0 */
    xorpd %xmm0, %xmm0      /* xmm0 = 0.0 (real) */
    xorpd %xmm1, %xmm1      /* xmm1 = 0.0 (imag) */
    
    xor %r8, %r8            /* r8 = j (input index) */
.L_j_loop:
    cmp %r12, %r8
    jge .L_j_loop_end
    
    /* Get x[j]: real in xmm2, imag in xmm3 */
    mov $0, %r9
    mov %r8, %rax
    shl $1, %rax
    movsd (%r14,%rax,8), %xmm2     /* xmm2 = x[j].real */
    movsd 8(%r14,%rax,8), %xmm3    /* xmm3 = x[j].imag */
    
    /* Compute m = (j*k) mod n */
    mov %r8, %rax
    imul %rbx, %rax
    xor %rdx, %rdx
    mov %r12, %rcx
    div %rcx
    mov %rdx, %r9           /* r9 = m = (j*k) mod n */
    
    /* Get w(m) */
    mov %r9, %rax
    cmp $1, %r12
    je .L_get_w_simple
    
    mov %r12, %r10
    shr $1, %r10            /* r10 = n/2 */
    
    cmp %r10, %rax
    jl .L_get_w_from_tw
    
    /* m >= n/2: w(m) = -tw[m - n/2] */
    sub %r10, %rax
    shl $1, %rax
    movsd (%r13,%rax,8), %xmm4     /* xmm4 = tw[m-n/2].real */
    movsd 8(%r13,%rax,8), %xmm5    /* xmm5 = tw[m-n/2].imag */
    xorpd %xmm6, %xmm6
    subsd %xmm4, %xmm6             /* xmm6 = -tw[m-n/2].real */
    xorpd %xmm7, %xmm7
    subsd %xmm5, %xmm7             /* xmm7 = -tw[m-n/2].imag */
    jmp .L_multiply_complex
    
.L_get_w_from_tw:
    /* m < n/2: w(m) = tw[m] */
    shl $1, %rax
    movsd (%r13,%rax,8), %xmm6     /* xmm6 = tw[m].real */
    movsd 8(%r13,%rax,8), %xmm7    /* xmm7 = tw[m].imag */
    jmp .L_multiply_complex
    
.L_get_w_simple:
    /* n == 1: w(0) = 1 */
    movsd .L_one(%rip), %xmm6
    xorpd %xmm7, %xmm7
    
.L_multiply_complex:
    /* Complex multiply: (a + bi) * (c + di) = (ac - bd) + (ad + bc)i */
    /* x[j] * w(m): xmm2 + xmm3*i times xmm6 + xmm7*i */
    movsd %xmm2, %xmm4
    movsd %xmm3, %xmm5
    
    mulsd %xmm6, %xmm4     /* xmm4 = x[j].real * w.real */
    mulsd %xmm7, %xmm5     /* xmm5 = x[j].imag * w.imag */
    subsd %xmm5, %xmm4     /* xmm4 = x[j].real*w.real - x[j].imag*w.imag */
    
    movsd %xmm2, %xmm5
    movsd %xmm3, %xmm8
    mulsd %xmm7, %xmm5     /* xmm5 = x[j].real * w.imag */
    mulsd %xmm6, %xmm8     /* xmm8 = x[j].imag * w.real */
    addsd %xmm8, %xmm5     /* xmm5 = x[j].real*w.imag + x[j].imag*w.real */
    
    /* Add to accumulator */
    addsd %xmm4, %xmm0     /* xmm0 += real part */
    addsd %xmm5, %xmm1     /* xmm1 += imag part */
    
    inc %r8
    jmp .L_j_loop
    
.L_j_loop_end:
    /* Store y[k] */
    mov %rbx, %rax
    shl $1, %rax
    movsd %xmm0, (%r15,%rax,8)     /* y[k].real */
    movsd %xmm1, 8(%r15,%rax,8)    /* y[k].imag */
    
    inc %rbx
    jmp .L_k_loop
    
.L_k_loop_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    
.L_n_eq_1:
    /* n == 1: y[0] = x[0] */
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    ret
    
.section .data
.L_one:
    .double 1.0
