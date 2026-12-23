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
    
    /* Calculate n/2 */
    mov %rdi, %rax
    shr $1, %rax          /* rax = n/2 */
    mov %rax, %r11        /* r11 = n/2 */
    
    /* Allocate temporary buffers on stack for even and odd results */
    /* Each buffer needs (n/2) * 16 bytes */
    mov %rax, %rbx
    shl $4, %rbx          /* rbx = (n/2) * 16 bytes (size of one buffer) */
    
    /* Align stack: we've pushed 7 regs (56 bytes). Current rsp is misaligned by 8.
       We need to subtract 2*rbx and ensure (rsp - 2*rbx) % 16 == 0 */
    mov %rbx, %rcx
    shl $1, %rcx          /* rcx = 2*rbx */
    sub %rcx, %rsp
    
    mov %rsp, %r8         /* r8 = even_out */
    lea (%rsp,%rbx,1), %r9 /* r9 = odd_out */
    
    /* Extract even-indexed elements: x[0], x[2], x[4], ... */
    xor %r10, %r10        /* r10 = index counter (0 to n/2-1) */
.Leven_loop:
    cmp %r11, %r10
    jge .Leven_done
    
    /* For even element i, source is x[2*i] */
    /* In bytes: i-th complex in x is at x + i*16 bytes */
    /* So even element i (which is x[2*i]) is at x + (2*i)*16 = x + i*32 */
    mov %r10, %rcx
    shl $5, %rcx          /* rcx = i*32 (byte offset in x for x[2*i]) */
    
    movsd (%r14,%rcx,1), %xmm0    /* x[2*i].real */
    movsd 8(%r14,%rcx,1), %xmm1   /* x[2*i].imag */
    
    /* Destination is even_out[i] at r8 + i*16 */
    mov %r10, %rbx
    shl $4, %rbx          /* rbx = i*16 */
    movsd %xmm0, (%r8,%rbx,1)
    movsd %xmm1, 8(%r8,%rbx,1)
    
    inc %r10
    jmp .Leven_loop
    
.Leven_done:
    /* Extract odd-indexed elements: x[1], x[3], x[5], ... */
    xor %r10, %r10
.Lodd_loop:
    cmp %r11, %r10
    jge .Lodd_done
    
    /* For odd element i, source is x[2*i+1] */
    /* In bytes: (2*i+1)*16 = i*32 + 16 */
    mov %r10, %rcx
    shl $5, %rcx          /* rcx = i*32 */
    add $16, %rcx         /* rcx = i*32 + 16 */
    
    movsd (%r14,%rcx,1), %xmm0    /* x[2*i+1].real */
    movsd 8(%r14,%rcx,1), %xmm1   /* x[2*i+1].imag */
    
    /* Destination: odd_out[i] at r9 + i*16 */
    mov %r10, %rbx
    shl $4, %rbx          /* rbx = i*16 */
    movsd %xmm0, (%r9,%rbx,1)
    movsd %xmm1, 8(%r9,%rbx,1)
    
    inc %r10
    jmp .Lodd_loop
    
.Lodd_done:
    /* Recursive FFT on even elements */
    mov %r11, %rdi        /* n/2 */
    mov %r13, %rsi        /* tw */
    mov %r8, %rdx         /* even as input */
    mov %r8, %rcx         /* even as output */
    call fft
    
    /* Recursive FFT on odd elements */
    mov %r11, %rdi        /* n/2 */
    mov %r13, %rsi        /* tw */
    mov %r9, %rdx         /* odd as input */
    mov %r9, %rcx         /* odd as output */
    call fft
    
    /* Combine results: y[k] = even[k] + tw[k] * odd[k] */
    /*                   y[k+n/2] = even[k] - tw[k] * odd[k] */
    xor %r10, %r10        /* k counter */
.Lcombine_loop:
    cmp %r11, %r10
    jge .Lcombine_done
    
    mov %r10, %rcx
    shl $4, %rcx          /* byte offset for complex number k in even/odd/tw */
    
    /* Load even[k] */
    movsd (%r8,%rcx,1), %xmm0    /* even_real */
    movsd 8(%r8,%rcx,1), %xmm1   /* even_imag */
    
    /* Load odd[k] */
    movsd (%r9,%rcx,1), %xmm2    /* odd_real */
    movsd 8(%r9,%rcx,1), %xmm3   /* odd_imag */
    
    /* Load tw[k] */
    movsd (%r13,%rcx,1), %xmm4   /* tw_real */
    movsd 8(%r13,%rcx,1), %xmm5  /* tw_imag */
    
    /* Multiply tw[k] * odd[k] */
    /* Real part: tw_real*odd_real - tw_imag*odd_imag */
    movapd %xmm2, %xmm6
    mulsd %xmm4, %xmm6           /* odd_real * tw_real */
    movapd %xmm3, %xmm7
    mulsd %xmm5, %xmm7           /* odd_imag * tw_imag */
    subsd %xmm7, %xmm6           /* real part */
    
    /* Imag part: tw_real*odd_imag + tw_imag*odd_real */
    movapd %xmm3, %xmm7
    mulsd %xmm4, %xmm7           /* odd_imag * tw_real */
    movapd %xmm2, %xmm10
    mulsd %xmm5, %xmm10          /* odd_real * tw_imag */
    addsd %xmm10, %xmm7          /* imag part */
    
    /* y[k] = even[k] + tw[k]*odd[k] */
    movapd %xmm0, %xmm8
    addsd %xmm6, %xmm8
    movapd %xmm1, %xmm9
    addsd %xmm7, %xmm9
    
    mov %r10, %rbx
    shl $4, %rbx
    movsd %xmm8, (%r15,%rbx,1)
    movsd %xmm9, 8(%r15,%rbx,1)
    
    /* y[k+n/2] = even[k] - tw[k]*odd[k] */
    movapd %xmm0, %xmm8
    subsd %xmm6, %xmm8
    movapd %xmm1, %xmm9
    subsd %xmm7, %xmm9
    
    mov %r10, %rbx
    shl $4, %rbx
    mov %r11, %rax
    shl $4, %rax          /* rax = (n/2)*16 */
    add %rax, %rbx        /* rbx = byte offset for y[k+n/2] */
    
    movsd %xmm8, (%r15,%rbx,1)
    movsd %xmm9, 8(%r15,%rbx,1)
    
    inc %r10
    jmp .Lcombine_loop
    
.Lcombine_done:
    /* Deallocate temporary buffers */
    mov %r11, %rbx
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
