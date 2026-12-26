/* FFT implementation in x86-64 assembly
 * void fft(long n, const double *tw, const double *x, double *y)
 * rdi = n, rsi = tw, rdx = x, rcx = y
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
    sub $32, %rsp
    
    /* Handle base case: n = 1 */
    cmp $1, %rdi
    je .Lbase_case
    
    /* Save arguments */
    mov %rdi, %r12          /* r12 = n */
    mov %rsi, %r13          /* r13 = tw */
    mov %rdx, %r14          /* r14 = x */
    mov %rcx, %r15          /* r15 = y */
    
    /* Allocate temporary buffers for even and odd indices */
    mov %r12, %rax
    shr $1, %rax            /* rax = n/2 */
    mov %rax, %rbx          /* rbx = n/2 */
    
    /* Allocate space for even and odd arrays: 2*(n/2)*sizeof(double) = n*8 bytes */
    lea (,%rax,16), %rax    /* rax = (n/2) * 16 bytes */
    sub %rax, %rsp          /* Space for even array */
    mov %rsp, %r8           /* r8 = even */
    sub %rax, %rsp          /* Space for odd array */
    mov %rsp, %r9           /* r9 = odd */
    
    /* Split x into even and odd */
    xor %r10, %r10          /* r10 = j counter */
    
.Lsplit_loop:
    cmp %rbx, %r10
    jge .Lsplit_done
    
    /* even[j] = x[2*j], x[2*j+1] */
    mov %r10, %rax
    shl $4, %rax            /* offset in bytes (2*j*8) */
    
    movsd (%r14, %rax), %xmm0
    movsd 8(%r14, %rax), %xmm1
    
    mov %r10, %r11
    shl $4, %r11            /* j * 16 */
    movsd %xmm0, (%r8, %r11)
    movsd %xmm1, 8(%r8, %r11)
    
    /* odd[j] = x[2*j+2], x[2*j+3] */
    movsd 16(%r14, %rax), %xmm0
    movsd 24(%r14, %rax), %xmm1
    
    movsd %xmm0, (%r9, %r11)
    movsd %xmm1, 8(%r9, %r11)
    
    inc %r10
    jmp .Lsplit_loop
    
.Lsplit_done:
    /* Recursively FFT the even and odd parts */
    /* fft(n/2, tw, even, y_even) */
    mov %rbx, %rdi
    mov %r13, %rsi
    mov %r8, %rdx
    mov %r15, %rcx
    call fft
    
    /* y_odd will be at y + n*sizeof(complex) = y + 2*n*8/2 */
    mov %r12, %rax
    shl $3, %rax            /* rax = n * 8 */
    lea (%r15, %rax), %rax  /* rax = y + n*8 */
    
    /* fft(n/2, tw, odd, y_odd) */
    mov %rbx, %rdi
    mov %r13, %rsi
    mov %r9, %rdx
    mov %rax, %rcx
    call fft
    
    /* Combine results using twiddle factors */
    xor %r10, %r10          /* r10 = k counter */
    
.Lcombine_loop:
    cmp %rbx, %r10
    jge .Lcombine_done
    
    /* Compute offsets */
    mov %r10, %rax
    shl $4, %rax            /* k * 16 (offset for complex number k) */
    
    /* Load y_even[k] */
    movsd (%r15, %rax), %xmm0   /* real */
    movsd 8(%r15, %rax), %xmm1  /* imag */
    
    /* Load y_odd[k] */
    mov %r12, %r11
    shl $3, %r11            /* n * 8 */
    movsd (%r11, %r15, 1), %xmm2   /* real - wait, fix this */
    
    /* Better approach: compute y_odd base address */
    mov %r12, %r11
    shl $3, %r11            /* n * 8 */
    add %r15, %r11          /* r11 = y + n*8 (y_odd base) */
    
    movsd (%r11, %rax), %xmm2   /* y_odd[k] real */
    movsd 8(%r11, %rax), %xmm3  /* y_odd[k] imag */
    
    /* Load tw[k] */
    movsd (%r13, %rax), %xmm4   /* real */
    movsd 8(%r13, %rax), %xmm5  /* imag */
    
    /* Compute tw[k] * y_odd[k] */
    movaps %xmm2, %xmm6
    movaps %xmm3, %xmm7
    
    mulsd %xmm4, %xmm6     /* real * tw_real */
    mulsd %xmm5, %xmm7     /* imag * tw_imag */
    movaps %xmm6, %xmm8
    subsd %xmm7, %xmm8     /* result_real = r*tr - i*ti */
    
    movaps %xmm2, %xmm6
    movaps %xmm3, %xmm7
    mulsd %xmm5, %xmm6     /* real * tw_imag */
    mulsd %xmm4, %xmm7     /* imag * tw_real */
    addsd %xmm7, %xmm6     /* result_imag = r*ti + i*tr */
    
    /* y[k] = y_even[k] + tw[k]*y_odd[k] */
    addsd %xmm8, %xmm0
    addsd %xmm6, %xmm1
    
    movsd %xmm0, (%r15, %rax)
    movsd %xmm1, 8(%r15, %rax)
    
    /* y[k+n/2] = y_even[k] - tw[k]*y_odd[k] */
    movsd (%r15, %rax), %xmm0   /* reload even real */
    movsd 8(%r15, %rax), %xmm1  /* reload even imag */
    
    subsd %xmm8, %xmm0
    subsd %xmm6, %xmm1
    
    mov %rbx, %r11
    shl $4, %r11            /* (n/2) * 16 */
    add %r15, %r11          /* y + n/2*16 = y + n*8 */
    
    movsd %xmm0, (%r11, %rax)
    movsd %xmm1, 8(%r11, %rax)
    
    inc %r10
    jmp .Lcombine_loop
    
.Lcombine_done:
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    
.Lbase_case:
    /* n = 1: y[0] = x[0], y[1] = x[1] */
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
