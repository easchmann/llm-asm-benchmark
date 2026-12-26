/* x86-64 assembly implementation of FFT function
   void fft(long n, const double *tw, const double *x, double *y)
   
   Arguments (System V calling convention):
   rdi = n (number of complex numbers)
   rsi = tw (twiddle factors, n/2 complex numbers)
   rdx = x (input, n complex numbers)
   rcx = y (output, n complex numbers)
*/

.globl fft
.text
fft:
    /* Save callee-saved registers */
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    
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
    /* Recursive FFT implementation using Cooley-Tukey algorithm
       Split into even and odd indices
    */
    
    mov %r12, %rax
    shr $1, %rax             /* rax = n/2 */
    
    /* Allocate temporary storage for even and odd FFTs */
    mov %rax, %rbx
    shl $4, %rbx             /* rbx = (n/2) * 16 bytes for 2 doubles */
    
    sub %rbx, %rsp           /* allocate space for y_even */
    mov %rsp, %r8            /* r8 = y_even */
    
    sub %rbx, %rsp           /* allocate space for y_odd */
    mov %rsp, %r9            /* r9 = y_odd */
    
    /* Prepare x_even and x_odd input arrays */
    sub %rbx, %rsp           /* allocate space for x_even */
    mov %rsp, %r10           /* r10 = x_even */
    
    sub %rbx, %rsp           /* allocate space for x_odd */
    mov %rsp, %r11           /* r11 = x_odd */
    
    /* Copy even and odd elements from x */
    xor %rax, %rax           /* index counter */
    
.L_split_loop:
    cmp %r12, %rax
    jge .L_split_done
    
    mov %rax, %rcx
    shr $1, %rcx             /* index in even/odd array */
    
    test $1, %rax
    jz .L_even_element
    
    /* Odd element */
    movsd 0(%r14,%rax,8), %xmm0
    movsd 8(%r14,%rax,8), %xmm1
    movsd %xmm0, 0(%r11,%rcx,8)
    movsd %xmm1, 8(%r11,%rcx,8)
    jmp .L_next_split
    
.L_even_element:
    movsd 0(%r14,%rax,8), %xmm0
    movsd 8(%r14,%rax,8), %xmm1
    movsd %xmm0, 0(%r10,%rcx,8)
    movsd %xmm1, 8(%r10,%rcx,8)
    
.L_next_split:
    inc %rax
    jmp .L_split_loop
    
.L_split_done:
    mov %r12, %rax
    shr $1, %rax             /* rax = n/2 */
    
    /* Save registers for recursive calls */
    mov %r12, -8(%rbp)       /* save n */
    mov %r13, -16(%rbp)      /* save tw */
    
    /* Call fft(n/2, tw, x_even, y_even) */
    mov %rax, %rdi           /* n/2 */
    mov %r13, %rsi           /* tw */
    mov %r10, %rdx           /* x_even */
    mov %r8, %rcx            /* y_even */
    call fft
    
    /* Call fft(n/2, tw, x_odd, y_odd) */
    mov -8(%rbp), %r12       /* restore n */
    mov %r12, %rax
    shr $1, %rax
    mov %rax, %rdi           /* n/2 */
    mov -16(%rbp), %rsi      /* tw */
    mov %r11, %rdx           /* x_odd */
    mov %r9, %rcx            /* y_odd */
    call fft
    
    /* Combine results */
    mov -8(%rbp), %r12       /* restore n */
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
    
    /* Multiply y_odd[k] * tw[k] */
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
    movapd %xmm0, %xmm10
    subsd %xmm6, %xmm10
    mov %rcx, %r11
    add %rax, %r11
    movsd %xmm10, 0(%r15,%r11,8)
    
    movapd %xmm1, %xmm10
    subsd %xmm7, %xmm10
    movsd %xmm10, 8(%r15,%r11,8)
    
    inc %rcx
    jmp .L_combine_loop
    
.L_combine_done:
    /* Deallocate temporary arrays */
    mov %r12, %rax
    shr $1, %rax
    mov %rax, %rbx
    shl $4, %rbx             /* rbx = (n/2) * 16 */
    lea 0(%rsp,%rbx,4), %rsp /* deallocate 4 arrays */
    
.L_done:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
