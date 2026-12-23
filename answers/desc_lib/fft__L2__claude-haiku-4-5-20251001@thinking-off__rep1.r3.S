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
    
    /* Handle base case: n = 1 */
    cmp $1, %rdi
    je .Lbase_case
    
    /* Save arguments */
    mov %rdi, %r12          /* r12 = n */
    mov %rsi, %r13          /* r13 = tw */
    mov %rdx, %r14          /* r14 = x */
    mov %rcx, %r15          /* r15 = y */
    
    /* Calculate n/2 */
    mov %r12, %rax
    shr $1, %rax            /* rax = n/2 */
    mov %rax, %rbx          /* rbx = n/2 */
    
    /* Allocate space for even and odd arrays: 2*(n/2)*sizeof(double) = n*8 bytes each */
    mov %rax, %r10
    shl $4, %r10            /* r10 = (n/2) * 16 bytes per array */
    
    /* Allocate: r10 (even) + r10 (odd) + maintain 16-byte alignment */
    mov %rsp, %r11
    sub %r10, %r11
    sub %r10, %r11
    and $-16, %r11          /* Align to 16 bytes */
    mov %r11, %rsp
    
    mov %rsp, %r8           /* r8 = even */
    lea (%rsp, %r10), %r9   /* r9 = odd */
    
    /* Split x into even and odd */
    xor %r10, %r10          /* r10 = j counter */
    
.Lsplit_loop:
    cmp %rbx, %r10
    jge .Lsplit_done
    
    /* even[j] = x[2*j], x[2*j+1] */
    mov %r10, %rax
    shl $4, %rax            /* offset in bytes (j * 16) */
    
    movsd (%r14, %rax), %xmm0
    movsd 8(%r14, %rax), %xmm1
    movsd %xmm0, (%r8, %rax)
    movsd %xmm1, 8(%r8, %rax)
    
    /* odd[j] = x[2*j+2], x[2*j+3] */
    movsd 16(%r14, %rax), %xmm0
    movsd 24(%r14, %rax), %xmm1
    movsd %xmm0, (%r9, %rax)
    movsd %xmm1, 8(%r9, %rax)
    
    inc %r10
    jmp .Lsplit_loop
    
.Lsplit_done:
    /* Recursively FFT the even and odd parts */
    /* fft(n/2, tw, even, y_even) where y_even points to y */
    mov %rbx, %rdi
    mov %r13, %rsi
    mov %r8, %rdx
    mov %r15, %rcx
    call fft
    
    /* y_odd will be at y + n*sizeof(double) = y + n*8 */
    mov %r12, %rax
    shl $3, %rax            /* rax = n * 8 */
    lea (%r15, %rax), %rax  /* rax = y + n*8 (y_odd base) */
    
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
    
    /* Compute offset for element k */
    mov %r10, %rax
    shl $4, %rax            /* k * 16 (offset for complex number k) */
    
    /* Load y_even[k] from y[k] */
    movsd (%r15, %rax), %xmm0   /* real */
    movsd 8(%r15, %rax), %xmm1  /* imag */
    
    /* Compute y_odd base address */
    mov %r12, %r11
    shl $3, %r11            /* n * 8 */
    add %r15, %r11          /* r11 = y + n*8 (y_odd base) */
    
    /* Load y_odd[k] */
    movsd (%r11, %rax), %xmm2   /* y_odd[k] real */
    movsd 8(%r11, %rax), %xmm3  /* y_odd[k] imag */
    
    /* Load tw[k] */
    movsd (%r13, %rax), %xmm4   /* tw[k] real */
    movsd 8(%r13, %rax), %xmm5  /* tw[k] imag */
    
    /* Compute tw[k] * y_odd[k] = (tr + i*ti) * (yr + i*yi) */
    /* = tr*yr - ti*yi + i(tr*yi + ti*yr) */
    
    /* Compute real part: tr*yr - ti*yi */
    movsd %xmm4, %xmm6
    mulsd %xmm2, %xmm6     /* tr * yr */
    
    movsd %xmm5, %xmm7
    mulsd %xmm3, %xmm7     /* ti * yi */
    subsd %xmm7, %xmm6     /* result_real */
    
    /* Compute imag part: tr*yi + ti*yr */
    movsd %xmm4, %xmm7
    mulsd %xmm3, %xmm7     /* tr * yi */
    
    movsd %xmm5, %xmm8
    mulsd %xmm2, %xmm8     /* ti * yr */
    addsd %xmm8, %xmm7     /* result_imag */
    
    /* y[k] = y_even[k] + tw[k]*y_odd[k] */
    movsd %xmm0, %xmm8
    movsd %xmm1, %xmm9
    addsd %xmm6, %xmm8
    addsd %xmm7, %xmm9
    
    movsd %xmm8, (%r15, %rax)
    movsd %xmm9, 8(%r15, %rax)
    
    /* y[k+n/2] = y_even[k] - tw[k]*y_odd[k] */
    subsd %xmm6, %xmm0
    subsd %xmm7, %xmm1
    
    mov %rbx, %r11
    shl $4, %r11            /* (n/2) * 16 */
    add %r15, %r11          /* y + (n/2)*16 */
    
    movsd %xmm0, (%r11, %rax)
    movsd %xmm1, 8(%r11, %rax)
    
    inc %r10
    jmp .Lcombine_loop
    
.Lcombine_done:
    /* Restore stack and return */
    mov %rbp, %rsp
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
