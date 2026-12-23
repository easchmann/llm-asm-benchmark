.globl fft
.text
fft:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Arguments:
       rdi = n
       rsi = tw
       rdx = x
       rcx = y
    */
    
    mov %rdi, %r12           /* r12 = n */
    mov %rsi, %r13           /* r13 = tw */
    mov %rdx, %r14           /* r14 = x */
    mov %rcx, %r15           /* r15 = y */
    
    /* Base case: n == 1 */
    cmp $1, %r12
    jne .L_recursive_case
    
    /* Copy x[0] to y[0] */
    movsd 0(%r14), %xmm0
    movsd 8(%r14), %xmm1
    movsd %xmm0, 0(%r15)
    movsd %xmm1, 8(%r15)
    jmp .L_done
    
.L_recursive_case:
    mov %r12, %rax
    shr $1, %rax             /* rax = n/2 */
    
    /* Calculate space needed for 4 temporary arrays (n/2 complex = n doubles each) */
    mov %rax, %rbx
    shl $4, %rbx             /* rbx = (n/2) * 16 bytes per complex number */
    
    /* Align stack to 16 bytes before call
       Current stack: 48 bytes of pushed registers, so rsp is 48 mod 16 = 0 mod 16
       We need to allocate 4*rbx bytes, keep alignment at -8 mod 16 before call
    */
    mov %rbx, %r10
    shl $2, %r10             /* r10 = 4 * rbx (total space for 4 arrays) */
    
    /* Align: (rsp - r10) should be 16-byte aligned, and after sub we need 8 mod 16 for call */
    mov %rsp, %r11
    sub %r10, %r11
    and $15, %r11
    je .L_aligned
    sub $(16 - %r11), %r10   /* add padding */
.L_aligned:
    sub %r10, %rsp
    
    /* Calculate array pointers */
    mov %rsp, %r8            /* r8 = y_even */
    mov %rbx, %r9
    add %r8, %r9             /* r9 = y_odd = y_even + n/2*16 */
    mov %rbx, %r10
    add %r9, %r10            /* r10 = x_even = y_odd + n/2*16 */
    mov %rbx, %r11
    add %r10, %r11           /* r11 = x_odd = x_even + n/2*16 */
    
    /* Copy even and odd elements from x */
    xor %rcx, %rcx           /* j = 0 */
    
.L_split_loop:
    cmp %r12, %rcx
    jge .L_split_done
    
    mov %rcx, %rax
    shr $1, %rax             /* index in even/odd array */
    
    test $1, %rcx
    jz .L_even_element
    
    /* Odd element: j is odd, store at index rax */
    movsd 0(%r14,%rcx,8), %xmm0
    movsd 8(%r14,%rcx,8), %xmm1
    movsd %xmm0, 0(%r11,%rax,8)
    movsd %xmm1, 8(%r11,%rax,8)
    jmp .L_next_split
    
.L_even_element:
    movsd 0(%r14,%rcx,8), %xmm0
    movsd 8(%r14,%rcx,8), %xmm1
    movsd %xmm0, 0(%r10,%rax,8)
    movsd %xmm1, 8(%r10,%rax,8)
    
.L_next_split:
    inc %rcx
    jmp .L_split_loop
    
.L_split_done:
    mov %r12, %rax
    shr $1, %rax             /* rax = n/2 */
    
    /* Call fft(n/2, tw, x_even, y_even) */
    mov %rax, %rdi
    mov %r13, %rsi
    mov %r10, %rdx
    mov %r8, %rcx
    call fft
    
    /* Call fft(n/2, tw, x_odd, y_odd) */
    mov %r12, %rax
    shr $1, %rax
    mov %rax, %rdi
    mov %r13, %rsi
    mov %r11, %rdx
    mov %r9, %rcx
    call fft
    
    /* Combine results */
    mov %r12, %rax
    shr $1, %rax             /* rax = n/2 */
    
    xor %rcx, %rcx           /* k = 0 */
    
.L_combine_loop:
    cmp %rax, %rcx
    jge .L_combine_done
    
    /* Load y_even[k] */
    movsd 0(%r8,%rcx,8), %xmm0   /* real part */
    movsd 8(%r8,%rcx,8), %xmm1   /* imag part */
    
    /* Load y_odd[k] */
    movsd 0(%r9,%rcx,8), %xmm2   /* real part */
    movsd 8(%r9,%rcx,8), %xmm3   /* imag part */
    
    /* Load twiddle factor tw[k] */
    movsd 0(%r13,%rcx,8), %xmm4  /* tw_real */
    movsd 8(%r13,%rcx,8), %xmm5  /* tw_imag */
    
    /* Multiply y_odd[k] * tw[k] using complex multiplication */
    movapd %xmm2, %xmm6
    mulsd %xmm4, %xmm6          /* y_odd_real * tw_real */
    movapd %xmm3, %xmm7
    mulsd %xmm5, %xmm7          /* y_odd_imag * tw_imag */
    subsd %xmm7, %xmm6          /* real part: yr*tr - yi*ti */
    
    movapd %xmm2, %xmm7
    mulsd %xmm5, %xmm7          /* y_odd_real * tw_imag */
    movapd %xmm3, %xmm10
    mulsd %xmm4, %xmm10         /* y_odd_imag * tw_real */
    addsd %xmm10, %xmm7         /* imag part: yr*ti + yi*tr */
    
    /* y[k] = y_even[k] + product */
    movapd %xmm0, %xmm10
    addsd %xmm6, %xmm10
    movsd %xmm10, 0(%r15,%rcx,8)
    
    movapd %xmm1, %xmm10
    addsd %xmm7, %xmm10
    movsd %xmm10, 8(%r15,%rcx,8)
    
    /* y[k + n/2] = y_even[k] - product */
    mov %rcx, %r11
    add %rax, %r11
    movapd %xmm0, %xmm10
    subsd %xmm6, %xmm10
    movsd %xmm10, 0(%r15,%r11,8)
    
    movapd %xmm1, %xmm10
    subsd %xmm7, %xmm10
    movsd %xmm10, 8(%r15,%r11,8)
    
    inc %rcx
    jmp .L_combine_loop
    
.L_combine_done:
    add %r10, %rsp            /* deallocate all temporary arrays */
    
.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
