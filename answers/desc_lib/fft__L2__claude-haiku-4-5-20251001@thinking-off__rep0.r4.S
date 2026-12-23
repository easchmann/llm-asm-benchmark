/* x86-64 assembly implementation of FFT using Cooley-Tukey algorithm */
/* void fft(long n, const double *tw, const double *x, double *y) */

.text
.globl fft
.type fft, @function

fft:
    /* rdi = n, rsi = tw, rdx = x, rcx = y */
    
    /* Base case: n == 1 */
    cmp $1, %rdi
    jne fft_recurse
    
    /* For n=1, y[0] = x[0], y[1] = x[1] */
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    ret

fft_recurse:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp
    sub $24, %rsp
    
    /* rdi = n, rsi = tw, rdx = x, rcx = y */
    mov %rdi, %r12        /* r12 = n */
    mov %rsi, %r13        /* r13 = tw */
    mov %rdx, %r14        /* r14 = x */
    mov %rcx, %r15        /* r15 = y */
    
    /* n/2 */
    mov %r12, %rax
    shr $1, %rax
    mov %rax, %rbx        /* rbx = n/2 */
    
    /* Allocate space for two n-element arrays (each element is complex = 2 doubles = 16 bytes) */
    mov %r12, %rax
    shl $4, %rax          /* n * 16 bytes total */
    sub %rax, %rsp
    mov %rsp, %rbp        /* rbp = base of temp space for even FFT output */
    
    mov %rbx, %rax
    shl $4, %rax          /* n/2 * 16 bytes */
    lea (%rbp,%rax), %r8  /* r8 = base of odd FFT output (temp_odd) */
    
    /* Recursively FFT even-indexed elements: fft(n/2, tw, x_even, y_even_temp) */
    /* x_even has stride 2: elements at x[0], x[2], x[4], ... */
    mov %rbx, %rdi
    mov %r13, %rsi
    
    /* x_even starts at x[0], but we need to extract every other element */
    /* We'll create the even array in a temporary location first */
    mov %r12, %rax
    shl $4, %rax
    sub %rax, %rsp         /* allocate another n*16 bytes */
    mov %rsp, %r9          /* r9 = temp space for copying even elements */
    
    /* Copy even-indexed elements: x[0], x[2], x[4], ... */
    xor %r10, %r10
copy_even_loop:
    cmp %rbx, %r10
    jge copy_even_done
    
    mov %r10, %rax
    shl $4, %rax           /* offset in complex array (16 bytes per complex) */
    
    mov %r10, %rcx
    shl $1, %rcx           /* 2*k for accessing x[2*k] in doubles */
    shl $3, %rcx           /* 2*k*8 bytes */
    
    movsd (%r14,%rcx), %xmm0
    movsd 8(%r14,%rcx), %xmm1
    movsd %xmm0, (%r9,%rax)
    movsd %xmm1, 8(%r9,%rax)
    
    inc %r10
    jmp copy_even_loop
    
copy_even_done:
    mov %rbx, %rdi
    mov %r13, %rsi
    mov %r9, %rdx
    mov %rbp, %rcx
    call fft
    
    /* Recursively FFT odd-indexed elements: fft(n/2, tw, x_odd, y_odd_temp) */
    /* Copy odd-indexed elements: x[1], x[3], x[5], ... */
    xor %r10, %r10
copy_odd_loop:
    cmp %rbx, %r10
    jge copy_odd_done
    
    mov %r10, %rax
    shl $4, %rax           /* offset in complex array */
    
    mov %r10, %rcx
    shl $1, %rcx           /* 2*k */
    inc %rcx               /* 2*k+1 */
    shl $3, %rcx           /* (2*k+1)*8 bytes */
    
    movsd (%r14,%rcx), %xmm0
    movsd 8(%r14,%rcx), %xmm1
    movsd %xmm0, (%r9,%rax)
    movsd %xmm1, 8(%r9,%rax)
    
    inc %r10
    jmp copy_odd_loop
    
copy_odd_done:
    mov %rbx, %rdi
    mov %r13, %rsi
    mov %r9, %rdx
    mov %r8, %rcx
    call fft
    
    /* Combine: y[k] = y_even[k] + tw[k] * y_odd[k] */
    /*          y[k+n/2] = y_even[k] - tw[k] * y_odd[k] */
    xor %r10, %r10
    
combine_loop:
    cmp %rbx, %r10
    jge combine_done
    
    mov %r10, %rax
    shl $4, %rax           /* offset in complex array (16 bytes per complex) */
    
    /* Load y_even[k] */
    movsd (%rbp,%rax), %xmm0       /* real */
    movsd 8(%rbp,%rax), %xmm1      /* imag */
    
    /* Load y_odd[k] */
    movsd (%r8,%rax), %xmm2        /* real */
    movsd 8(%r8,%rax), %xmm3       /* imag */
    
    /* Load twiddle factor tw[k] */
    mov %r10, %rcx
    shl $3, %rcx                   /* k*8 bytes (2 doubles for complex) */
    movsd (%r13,%rcx), %xmm4       /* tw_real */
    movsd 8(%r13,%rcx), %xmm5      /* tw_imag */
    
    /* Multiply: y_odd[k] * tw[k] = (a+bi)(c+di) = (ac-bd) + (ad+bc)i */
    movapd %xmm2, %xmm6
    movapd %xmm3, %xmm7
    mulsd %xmm4, %xmm6       /* a*c */
    mulsd %xmm5, %xmm7       /* b*d */
    subsd %xmm7, %xmm6       /* real = ac - bd */
    
    movapd %xmm2, %xmm7
    movapd %xmm3, %xmm9
    mulsd %xmm5, %xmm7       /* a*d */
    mulsd %xmm4, %xmm9       /* b*c */
    addsd %xmm9, %xmm7       /* imag = ad + bc */
    
    /* y[k] = y_even[k] + product */
    movapd %xmm0, %xmm8
    movapd %xmm1, %xmm9
    addsd %xmm6, %xmm8       /* real */
    addsd %xmm7, %xmm9       /* imag */
    
    mov %r10, %r11
    shl $4, %r11             /* index into y */
    movsd %xmm8, (%r15,%r11)
    movsd %xmm9, 8(%r15,%r11)
    
    /* y[k + n/2] = y_even[k] - product */
    subsd %xmm6, %xmm0
    subsd %xmm7, %xmm1
    
    mov %rbx, %r11
    shl $4, %r11             /* n/2 * 16 */
    add %r11, %r11
    shl $2, %r11
    
    mov %r10, %r11
    add %rbx, %r11
    shl $4, %r11             /* (k + n/2) * 16 */
    
    movsd %xmm0, (%r15,%r11)
    movsd %xmm1, 8(%r15,%r11)
    
    inc %r10
    jmp combine_loop
    
combine_done:
    /* Deallocate temporary arrays */
    mov %r12, %rax
    shl $4, %rax
    add %rax, %rsp
    mov %r12, %rax
    shl $4, %rax
    add %rax, %rsp
    
    add $24, %rsp
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
