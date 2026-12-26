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
    shl $4, %rbx          /* rbx = (n/2) * 16 bytes */
    
    /* Allocate 2 buffers: 2*rbx bytes total */
    mov %rbx, %rcx
    shl $1, %rcx          /* rcx = 2*rbx */
    
    /* We've pushed 7 regs = 56 bytes. Need to align to 16 after allocation.
       Current rsp is at (original_rsp - 56). We need:
       (rsp - 2*rbx) % 16 == 0
       We currently have rsp % 16 == (original_rsp - 56) % 16 == (original_rsp - 8) % 16
       If original_rsp % 16 == 0, then current rsp % 16 == 8.
       After subtracting 2*rbx, we need 0. So 2*rbx % 16 must equal 8.
       Since rbx = (n/2)*16, we have 2*rbx = n*16, which is always multiple of 16.
       So we need additional adjustment. */
    
    sub %rcx, %rsp
    
    /* Now rsp might be misaligned. We need rsp % 16 == 0 before call.
       At entry, rsp % 16 == 8. After push 7 regs, rsp % 16 == 0.
       After sub 2*rbx (multiple of 16), rsp % 16 == 0. Good! */
    
    mov %rsp, %r8         /* r8 = even_out */
    lea (%rsp,%rbx,1), %r9 /* r9 = odd_out */
    
    /* Extract even-indexed elements: x[0], x[2], x[4], ... */
    xor %r10, %r10        /* r10 = counter (0 to n/2-1) */
.Leven_loop:
    cmp %r11, %r10
    jge .Leven_done
    
    /* even[i] = x[2*i]
       byte offset of x[2*i]: (2*i)*16 = i*32 */
    mov %r10, %rax
    shl $5, %rax          /* rax = i*32 */
    
    movsd (%r14,%rax), %xmm0    /* x[2*i].real */
    movsd 8(%r14,%rax), %xmm1   /* x[2*i].imag */
    
    /* Store at even_out[i]: offset i*16 */
    mov %r10, %rcx
    shl $4, %rcx
    movsd %xmm0, (%r8,%rcx)
    movsd %xmm1, 8(%r8,%rcx)
    
    inc %r10
    jmp .Leven_loop
    
.Leven_done:
    /* Extract odd-indexed elements: x[1], x[3], x[5], ... */
    xor %r10, %r10
.Lodd_loop:
    cmp %r11, %r10
    jge .Lodd_done
    
    /* odd[i] = x[2*i+1]
       byte offset of x[2*i+1]: (2*i+1)*16 = i*32 + 16 */
    mov %r10, %rax
    shl $5, %rax          /* rax = i*32 */
    add $16, %rax         /* rax = i*32 + 16 */
    
    movsd (%r14,%rax), %xmm0    /* x[2*i+1].real */
    movsd 8(%r14,%rax), %xmm1   /* x[2*i+1].imag */
    
    /* Store at odd_out[i]: offset i*16 */
    mov %r10, %rcx
    shl $4, %rcx
    movsd %xmm0, (%r9,%rcx)
    movsd %xmm1, 8(%r9,%rcx)
    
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
    
    mov %r10, %rax
    shl $4, %rax          /* byte offset for complex number k */
    
    /* Load even[k] */
    movsd (%r8,%rax), %xmm0    /* even_real */
    movsd 8(%r8,%rax), %xmm1   /* even_imag */
    
    /* Load odd[k] */
    movsd (%r9,%rax), %xmm2    /* odd_real */
    movsd 8(%r9,%rax), %xmm3   /* odd_imag */
    
    /* Load tw[k] */
    movsd (%r13,%rax), %xmm4   /* tw_real */
    movsd 8(%r13,%rax), %xmm5  /* tw_imag */
    
    /* Multiply tw[k] * odd[k] = (a+bi)(c+di) = ac-bd + (ad+bc)i */
    /* Real part: tw_real*odd_real - tw_imag*odd_imag */
    movapd %xmm4, %xmm6
    mulsd %xmm2, %xmm6           /* tw_real * odd_real */
    movapd %xmm5, %xmm7
    mulsd %xmm3, %xmm7           /* tw_imag * odd_imag */
    subsd %xmm7, %xmm6           /* real part of product */
    
    /* Imag part: tw_real*odd_imag + tw_imag*odd_real */
    movapd %xmm4, %xmm7
    mulsd %xmm3, %xmm7           /* tw_real * odd_imag */
    movapd %xmm5, %xmm10
    mulsd %xmm2, %xmm10          /* tw_imag * odd_real */
    addsd %xmm10, %xmm7          /* imag part of product */
    
    /* y[k] = even[k] + product */
    movapd %xmm0, %xmm8
    addsd %xmm6, %xmm8
    movapd %xmm1, %xmm9
    addsd %xmm7, %xmm9
    
    mov %r10, %rcx
    shl $4, %rcx
    movsd %xmm8, (%r15,%rcx)
    movsd %xmm9, 8(%r15,%rcx)
    
    /* y[k+n/2] = even[k] - product */
    movapd %xmm0, %xmm8
    subsd %xmm6, %xmm8
    movapd %xmm1, %xmm9
    subsd %xmm7, %xmm9
    
    mov %r10, %rcx
    shl $4, %rcx
    mov %r11, %rdx
    shl $4, %rdx          /* rdx = (n/2)*16 */
    add %rdx, %rcx        /* rcx = byte offset for y[k+n/2] */
    
    movsd %xmm8, (%r15,%rcx)
    movsd %xmm9, 8(%r15,%rcx)
    
    inc %r10
    jmp .Lcombine_loop
    
.Lcombine_done:
    /* Deallocate temporary buffers */
    mov %r11, %rax
    shl $5, %rax          /* 2 * (n/2) * 16 bytes = n * 16 */
    add %rax, %rsp
    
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
