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
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 64
    
    mov r12, rdi        /* n */
    mov r13, rsi        /* tw */
    mov r14, rdx        /* x */
    mov r15, rcx        /* y */
    
    /* Calculate bits = log2(n) */
    xor r8, r8          /* bits */
    mov rax, 1
.find_bits:
    cmp rax, r12
    jge .bits_done
    inc r8
    shl rax, 1
    jmp .find_bits
.bits_done:
    
    /* Bit-reverse copy: for i in 0..n-1 */
    xor r9, r9          /* i */
.bit_rev_loop:
    cmp r9, r12
    jge .bit_rev_done
    
    /* Calculate bit-reversed index */
    xor r10, r10        /* r = 0 */
    xor r11, r11        /* b = 0 */
.br_inner:
    cmp r11, r8
    jge .br_inner_done
    
    mov rax, r9
    mov rcx, r11
    shr rax, cl         /* (i >> b) */
    and rax, 1
    
    mov rcx, r8
    sub rcx, 1
    sub rcx, r11        /* bits - 1 - b */
    shl rax, cl
    or r10, rax
    
    inc r11
    jmp .br_inner
.br_inner_done:
    
    /* Copy x[2*i..2*i+1] to y[2*r..2*r+1] */
    mov rax, r9
    shl rax, 4
    mov rbx, r10
    shl rbx, 4
    
    movsd xmm0, [r14 + rax]
    movsd [r15 + rbx], xmm0
    movsd xmm0, [r14 + rax + 8]
    movsd [r15 + rbx + 8], xmm0
    
    inc r9
    jmp .bit_rev_loop
.bit_rev_done:
    
    /* FFT loops */
    mov r8, 2           /* len = 2 */
.len_loop:
    cmp r8, r12
    jg .len_loop_done
    
    mov r9, r8
    shr r9, 1           /* half = len/2 */
    
    /* step = n / len */
    mov rax, r12
    xor rdx, rdx
    mov rcx, r8
    div rcx
    mov r10, rax        /* step */
    
    xor r11, r11        /* s */
.s_loop:
    cmp r11, r12
    jge .s_loop_done
    
    xor rbx, rbx        /* j */
.j_loop:
    cmp rbx, r9
    jge .j_loop_done
    
    /* wr = tw[2*j*step], wi = tw[2*j*step+1] */
    mov rax, rbx
    imul rax, r10
    shl rax, 4
    movsd xmm0, [r13 + rax]
    movsd xmm1, [r13 + rax + 8]
    
    /* a = y + 2*(s+j), b = y + 2*(s+j+half) */
    mov rax, r11
    add rax, rbx
    shl rax, 4
    
    mov rdx, rax
    mov rcx, r9
    shl rcx, 4
    add rdx, rcx
    
    /* Load values */
    movsd xmm2, [r15 + rax]
    movsd xmm3, [r15 + rax + 8]
    movsd xmm4, [r15 + rdx]
    movsd xmm5, [r15 + rdx + 8]
    
    /* tr = wr*b[0] - wi*b[1] */
    movsd xmm6, xmm0
    mulsd xmm6, xmm4
    movsd xmm7, xmm1
    mulsd xmm7, xmm5
    subsd xmm6, xmm7
    
    /* ti = wr*b[1] + wi*b[0] */
    movsd xmm7, xmm0
    mulsd xmm7, xmm5
    movsd xmm8, xmm1
    mulsd xmm8, xmm4
    addsd xmm7, xmm8
    
    /* b[0] = a[0] - tr */
    movsd xmm8, xmm2
    subsd xmm8, xmm6
    movsd [r15 + rdx], xmm8
    
    /* b[1] = a[1] - ti */
    movsd xmm8, xmm3
    subsd xmm8, xmm7
    movsd [r15 + rdx + 8], xmm8
    
    /* a[0] = a[0] + tr */
    addsd xmm2, xmm6
    movsd [r15 + rax], xmm2
    
    /* a[1] = a[1] + ti */
    addsd xmm3, xmm7
    movsd [r15 + rax + 8], xmm3
    
    inc rbx
    jmp .j_loop
.j_loop_done:
    
    add r11, r8
    jmp .s_loop
.s_loop_done:
    
    shl r8, 1
    jmp .len_loop
.len_loop_done:
    
    add rsp, 64
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
