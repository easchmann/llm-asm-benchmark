.globl fft

fft:
    # rdi = n
    # rsi = tw
    # rdx = x
    # rcx = y
    
    cmp $1, %rdi
    jne .Lrecursive_case
    
    # Base case: n == 1
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    ret
    
.Lrecursive_case:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    
    mov %rdi, %r12      # r12 = n
    mov %rsi, %r13     # r13 = tw
    mov %rdx, %r14     # r14 = x
    mov %rcx, %r15     # r15 = y
    
    # Allocate stack space: 4 arrays of size n elements (doubles)
    mov %r12, %rax
    shl $5, %rax        # n * 8 * 4
    sub %rax, %rsp
    and $-16, %rsp
    
    mov %rsp, %rbx      # rbx = even_x
    mov %rbx, %r8
    add %r12, %r8
    shl $3, %r8         # r8 = odd_x
    mov %r8, %r9
    add %r12, %r9
    shl $3, %r9         # r9 = even_y
    mov %r9, %r10
    add %r12, %r10
    shl $3, %r10        # r10 = odd_y
    
    # Split even/odd elements
    xor %rax, %rax
.Lsplit_loop:
    cmp %r12, %rax
    jge .Lsplit_done
    
    mov %rax, %rcx
    shl $4, %rcx        # rcx = rax * 16 (2 doubles per complex)
    
    # even_x[rax] = x[2*rax]
    movsd (%r14, %rcx), %xmm0
    movsd %xmm0, (%rbx, %rcx)
    movsd 8(%r14, %rcx), %xmm1
    movsd %xmm1, 8(%rbx, %rcx)
    
    # odd_x[rax] = x[2*rax + 2]
    movsd 16(%r14, %rcx), %xmm0
    movsd %xmm0, (%r8, %rcx)
    movsd 24(%r14, %rcx), %xmm1
    movsd %xmm1, 8(%r8, %rcx)
    
    add $1, %rax
    jmp .Lsplit_loop
    
.Lsplit_done:
    # Recursive calls
    mov %r12, %rdi
    shr $1, %rdi
    mov %r13, %rsi
    mov %rbx, %rdx
    mov %r9, %rcx
    call fft
    
    mov %r12, %rdi
    shr $1, %rdi
    mov %r13, %rsi
    mov %r8, %rdx
    mov %r10, %rcx
    call fft
    
    # Combine
    mov %r12, %rax
    shr $1, %rax
    xor %rbx, %rbx
    
.Lcombine_loop:
    cmp %rax, %rbx
    jge .Lcombine_done
    
    mov %rbx, %rcx
    shl $4, %rcx
    
    # Load values
    movsd (%r9, %rcx), %xmm0    # even_y.real
    movsd 8(%r9, %rcx), %xmm1   # even_y.imag
    movsd (%r13, %rcx), %xmm2   # tw.real
    movsd 8(%r13, %rcx), %xmm3  # tw.imag
    movsd (%r10, %rcx), %xmm4   # odd_y.real
    movsd 8(%r10, %rcx), %xmm5  # odd_y.imag
    
    # Complex multiply: tw * odd_y
    movsd %xmm2, %xmm6
    mulsd %xmm4, %xmm6
    movsd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6         # real
    
    movsd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    movsd %xmm3, %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7         # imag
    
    # y[k] = even + product
    movsd %xmm0, %xmm8
    addsd %xmm6, %xmm8
    movsd %xmm1, %xmm9
    addsd %xmm7, %xmm9
    
    movsd %xmm8, (%r15, %rcx)
    movsd %xmm9, 8(%r15, %rcx)
    
    # y[k+n/2] = even - product
    movsd %xmm0, %xmm8
    subsd %xmm6, %xmm8
    movsd %xmm1, %xmm9
    subsd %xmm7, %xmm9
    
    mov %rax, %r11
    shl $4, %r11
    add %rcx, %r11
    movsd %xmm8, (%r15, %r11)
    movsd %xmm9, 8(%r15, %r11)
    
    add $1, %rbx
    jmp .Lcombine_loop
    
.Lcombine_done:
    mov %rbp, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
