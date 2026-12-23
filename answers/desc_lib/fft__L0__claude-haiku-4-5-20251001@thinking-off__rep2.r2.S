.globl fft

/*
 * void fft(long n, const double *tw, const double *x, double *y)
 * 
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
    sub $64, %rsp
    
    mov %rdi, %r12        /* n */
    mov %rsi, %r13        /* tw */
    mov %rdx, %r14        /* x */
    mov %rcx, %r15        /* y */
    
    /* Calculate bits = log2(n) */
    xor %r8d, %r8d        /* bits */
    mov $1, %rax
.find_bits:
    cmp %r12, %rax
    jge .bits_done
    inc %r8d
    shl %rax
    jmp .find_bits
.bits_done:
    
    /* Bit-reverse copy: for i in 0..n-1 */
    xor %r9, %r9          /* i */
.bit_rev_loop:
    cmp %r12, %r9
    jge .bit_rev_done
    
    /* Calculate bit-reversed index */
    xor %r10, %r10        /* r = 0 */
    xor %r11d, %r11d      /* b = 0 */
.br_inner:
    cmp %r8d, %r11d
    jge .br_inner_done
    
    mov %r9d, %eax
    mov %r11d, %ecx
    shr %cl, %eax         /* (i >> b) */
    and $1, %eax
    
    mov %r8d, %ecx
    sub %r11d, %ecx
    dec %ecx               /* bits - 1 - b */
    shl %cl, %eax
    or %rax, %r10
    
    inc %r11d
    jmp .br_inner
.br_inner_done:
    
    /* Copy x[2*i..2*i+1] to y[2*r..2*r+1] */
    mov %r9, %rax
    shl $4, %rax
    mov %r10, %rbx
    shl $4, %rbx
    
    movsd (%r14, %rax), %xmm0
    movsd %xmm0, (%r15, %rbx)
    movsd 8(%r14, %rax), %xmm0
    movsd %xmm0, 8(%r15, %rbx)
    
    inc %r9
    jmp .bit_rev_loop
.bit_rev_done:
    
    /* FFT loops */
    mov $2, %r8           /* len = 2 */
.len_loop:
    cmp %r12, %r8
    jg .len_loop_done
    
    mov %r8, %r9
    shr %r9               /* half = len/2 */
    
    /* step = n / len */
    mov %r12, %rax
    xor %rdx, %rdx
    mov %r8, %rcx
    div %rcx
    mov %rax, %r10        /* step */
    
    xor %r11, %r11        /* s */
.s_loop:
    cmp %r12, %r11
    jge .s_loop_done
    
    xor %rbx, %rbx        /* j */
.j_loop:
    cmp %r9, %rbx
    jge .j_loop_done
    
    /* wr = tw[2*j*step], wi = tw[2*j*step+1] */
    mov %rbx, %rax
    imul %r10, %rax
    shl $4, %rax
    movsd (%r13, %rax), %xmm0
    movsd 8(%r13, %rax), %xmm1
    
    /* a = y + 2*(s+j), b = y + 2*(s+j+half) */
    mov %r11, %rax
    add %rbx, %rax
    shl $4, %rax
    
    mov %rax, %rdx
    mov %r9, %rcx
    shl $4, %rcx
    add %rcx, %rdx
    
    /* Load values */
    movsd (%r15, %rax), %xmm2
    movsd 8(%r15, %rax), %xmm3
    movsd (%r15, %rdx), %xmm4
    movsd 8(%r15, %rdx), %xmm5
    
    /* tr = wr*b[0] - wi*b[1] */
    movsd %xmm0, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm1, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    
    /* ti = wr*b[1] + wi*b[0] */
    movsd %xmm0, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm1, %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7
    
    /* b[0] = a[0] - tr */
    movsd %xmm2, %xmm8
    subsd %xmm6, %xmm8
    movsd %xmm8, (%r15, %rdx)
    
    /* b[1] = a[1] - ti */
    movsd %xmm3, %xmm8
    subsd %xmm7, %xmm8
    movsd %xmm8, 8(%r15, %rdx)
    
    /* a[0] = a[0] + tr */
    addsd %xmm6, %xmm2
    movsd %xmm2, (%r15, %rax)
    
    /* a[1] = a[1] + ti */
    addsd %xmm7, %xmm3
    movsd %xmm3, 8(%r15, %rax)
    
    inc %rbx
    jmp .j_loop
.j_loop_done:
    
    add %r8, %r11
    jmp .s_loop
.s_loop_done:
    
    shl %r8
    jmp .len_loop
.len_loop_done:
    
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
