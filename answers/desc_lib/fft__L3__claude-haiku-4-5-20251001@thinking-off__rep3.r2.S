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
    sub $8, %rsp              /* Space for saving allocation size */
    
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
    
    /* Calculate space needed for 4 temporary arrays */
    mov %rax, %rbx
    shl $4, %rbx             /* rbx = (n/2) * 16 */
    mov %rbx, %r10
    shl $2, %r10             /* r10 = 4 * rbx */
    
    /* Align and allocate */
    mov %rsp, %r8
    sub %r10, %r8
    and $15, %r8
    
    mov %r10, %r9
    test %r8, %r8
    jz .L_skip_pad
    mov $16, %r8
    sub %r8, %r8
    add %r8, %r9
.L_skip_pad:
    
    /* Save allocation size */
    mov %r9, -8(%rbp)
    
    sub %r9, %rsp
    
    /* Set up pointers */
    mov %rsp, %r8            /* y_even */
    lea (%r8,%rbx), %r9      /* y_odd */
    lea (%r9,%rbx), %r10     /* x_even */
    lea (%r10,%rbx), %r11    /* x_odd */
    
    /* Split x into even and odd */
    xor %rcx, %rcx
.L_split_loop:
    cmp %r12, %rcx
    jge .L_split_done
    
    mov %rcx, %rax
    shr $1, %rax
    
    test $1, %rcx
    jz .L_is_even
    
    movsd 0(%r14,%rcx,8), %xmm0
    movsd 8(%r14,%rcx,8), %xmm1
    movsd %xmm0, 0(%r11,%rax,8)
    movsd %xmm1, 8(%r11,%rax,8)
    jmp .L_split_next
    
.L_is_even:
    movsd 0(%r14,%rcx,8), %xmm0
    movsd 8(%r14,%rcx,8), %xmm1
    movsd %xmm0, 0(%r10,%rax,8)
    movsd %xmm1, 8(%r10,%rax,8)
    
.L_split_next:
    inc %rcx
    jmp .L_split_loop
    
.L_split_done:
    mov %r12, %rax
    shr $1, %rax
    
    /* fft(n/2, tw, x_even, y_even) */
    mov %rax, %rdi
    mov %r13, %rsi
    mov %r10, %rdx
    mov %r8, %rcx
    call fft
    
    /* fft(n/2, tw, x_odd, y_odd) */
    mov %r12, %rax
    shr $1, %rax
    mov %rax, %rdi
    mov %r13, %rsi
    mov %r11, %rdx
    mov %r9, %rcx
    call fft
    
    /* Combine */
    mov %r12, %rax
    shr $1, %rax
    xor %rcx, %rcx
    
.L_combine_loop:
    cmp %rax, %rcx
    jge .L_combine_done
    
    movsd 0(%r8,%rcx,8), %xmm0
    movsd 8(%r8,%rcx,8), %xmm1
    movsd 0(%r9,%rcx,8), %xmm2
    movsd 8(%r9,%rcx,8), %xmm3
    movsd 0(%r13,%rcx,8), %xmm4
    movsd 8(%r13,%rcx,8), %xmm5
    
    movapd %xmm2, %xmm6
    mulsd %xmm4, %xmm6
    movapd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    
    movapd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    movapd %xmm3, %xmm10
    mulsd %xmm4, %xmm10
    addsd %xmm10, %xmm7
    
    movapd %xmm0, %xmm10
    addsd %xmm6, %xmm10
    movsd %xmm10, 0(%r15,%rcx,8)
    
    movapd %xmm1, %xmm10
    addsd %xmm7, %xmm10
    movsd %xmm10, 8(%r15,%rcx,8)
    
    mov %rcx, %r10
    add %rax, %r10
    
    movapd %xmm0, %xmm10
    subsd %xmm6, %xmm10
    movsd %xmm10, 0(%r15,%r10,8)
    
    movapd %xmm1, %xmm10
    subsd %xmm7, %xmm10
    movsd %xmm10, 8(%r15,%r10,8)
    
    inc %rcx
    jmp .L_combine_loop
    
.L_combine_done:
    mov -8(%rbp), %r10
    add %r10, %rsp
    
.L_done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
