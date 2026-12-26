.section .text
.globl fft

/* void fft(long n, const double *tw, const double *x, double *y)
 * rdi: n (number of complex numbers)
 * rsi: tw (twiddle factors, n/2 complex numbers)
 * rdx: x (input, n complex numbers)
 * rcx: y (output, n complex numbers)
 */
fft:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Base case: n == 1 */
    cmp $1, %rdi
    je .Lbase_case
    
    /* Save parameters */
    mov %rdi, %r12        /* r12 = n */
    mov %rsi, %r13        /* r13 = tw */
    mov %rdx, %r14        /* r14 = x */
    mov %rcx, %r15        /* r15 = y */
    
    /* Recursive case: split into even and odd */
    mov %rdi, %rax
    shr $1, %rax          /* rax = n/2 */
    
    /* Allocate temporary buffers on stack for even and odd results */
    mov %rax, %rbx
    shl $4, %rbx          /* rbx = (n/2) * 16 bytes */
    sub %rbx, %rsp
    sub %rbx, %rsp        /* Allocate 2 * (n/2) * 16 = n * 16 bytes */
    mov %rsp, %r8         /* r8 = even_out */
    lea (%rsp,%rbx,1), %r9 /* r9 = odd_out */
    
    /* Extract even-indexed elements: x[0], x[2], x[4], ... */
    xor %r10, %r10        /* r10 = index counter */
.Leven_loop:
    cmp %rax, %r10
    jge .Leven_done
    mov %r10, %rcx
    shl $3, %rcx          /* multiply by 8 */
    
    movsd (%r14,%rcx,2), %xmm0    /* x[2*r10] */
    movsd 8(%r14,%rcx,2), %xmm1   /* x[2*r10+1] */
    
    mov %r10, %rcx
    shl $4, %rcx
    movsd %xmm0, (%r8,%rcx,1)
    movsd %xmm1, 8(%r8,%rcx,1)
    
    inc %r10
    jmp .Leven_loop
    
.Leven_done:
    /* Extract odd-indexed elements: x[1], x[3], x[5], ... */
    xor %r10, %r10
.Lodd_loop:
    cmp %rax, %r10
    jge .Lodd_done
    mov %r10, %rcx
    lea 1(%rcx), %rcx     /* rcx = 2*r10 + 1 */
    shl $3, %rcx
    
    movsd (%r14,%rcx), %xmm0      /* x[2*r10+1] (real of odd) */
    movsd 8(%r14,%rcx), %xmm1     /* x[2*r10+2] (imag of odd) */
    
    mov %r10, %rcx
    shl $4, %rcx
    movsd %xmm0, (%r9,%rcx,1)
    movsd %xmm1, 8(%r9,%rcx,1)
    
    inc %r10
    jmp .Lodd_loop
    
.Lodd_done:
    /* Recursive FFT on even elements */
    mov %rax, %rdi        /* n/2 */
    mov %r13, %rsi        /* tw */
    mov %r8, %rdx         /* even_out as input */
    mov %r8, %rcx         /* even_out as output */
    call fft
    
    /* Recursive FFT on odd elements */
    mov %rax, %rdi        /* n/2 */
    mov %r13, %rsi        /* tw */
    mov %r9, %rdx         /* odd_out as input */
    mov %r9, %rcx         /* odd_out as output */
    call fft
    
    /* Combine results: y[k] = even[k] + tw[k] * odd[k] */
    /*                   y[k+n/2] = even[k] - tw[k] * odd[k] */
    xor %r10, %r10        /* k counter */
.Lcombine_loop:
    cmp %rax, %r10
    jge .Lcombine_done
    
    /* Load even[k] */
    mov %r10, %rcx
    shl $4, %rcx
    movsd (%r8,%rcx,1), %xmm0    /* even_real */
    movsd 8(%r8,%rcx,1), %xmm1   /* even_imag */
    
    /* Load odd[k] */
    movsd (%r9,%rcx,1), %xmm2    /* odd_real */
    movsd 8(%r9,%rcx,1), %xmm3   /* odd_imag */
    
    /* Load tw[k] */
    mov %r10, %rcx
    shl $4, %rcx
    movsd (%r13,%rcx,1), %xmm4   /* tw_real */
    movsd 8(%r13,%rcx,1), %xmm5  /* tw_imag */
    
    /* Multiply tw[k] * odd[k] */
    movapd %xmm2, %xmm6
    mulsd %xmm4, %xmm6           /* odd_real * tw_real */
    movapd %xmm3, %xmm7
    mulsd %xmm5, %xmm7           /* odd_imag * tw_imag */
    subsd %xmm7, %xmm6           /* real part: or*tr - oi*ti */
    
    movapd %xmm2, %xmm7
    mulsd %xmm5, %xmm7           /* odd_real * tw_imag */
    movapd %xmm3, %xmm8
    mulsd %xmm4, %xmm8           /* odd_imag * tw_real */
    addsd %xmm8, %xmm7           /* imag part: or*ti + oi*tr */
    
    /* y[k] = even[k] + tw[k]*odd[k] */
    mov %r10, %rcx
    shl $4, %rcx
    movsd %xmm0, %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm1, %xmm9
    addsd %xmm7, %xmm9
    
    movsd %xmm8, (%r15,%rcx,1)
    movsd %xmm9, 8(%r15,%rcx,1)
    
    /* y[k+n/2] = even[k] - tw[k]*odd[k] */
    movsd %xmm0, %xmm8
    subsd %xmm6, %xmm8
    movsd %xmm1, %xmm9
    subsd %xmm7, %xmm9
    
    mov %rax, %rcx
    shl $4, %rcx
    mov %r10, %rbx
    shl $4, %rbx
    add %rcx, %rbx
    
    movsd %xmm8, (%r15,%rbx,1)
    movsd %xmm9, 8(%r15,%rbx,1)
    
    inc %r10
    jmp .Lcombine_loop
    
.Lcombine_done:
    /* Deallocate temporary buffers */
    mov %rax, %rbx
    shl $5, %rbx          /* 2 * (n/2) * 16 bytes */
    add %rbx, %rsp
    
    jmp .Lend
    
.Lbase_case:
    /* n == 1: y[0] = x[0] */
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    
.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
