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
    sub $8, %rsp
    
    mov %rdi, %r12      # r12 = n
    mov %rsi, %r13     # r13 = tw
    mov %rdx, %r14     # r14 = x
    mov %rcx, %r15     # r15 = y
    
    # Allocate stack space for 4 arrays, each with n doubles
    mov %r12, %rax
    shl $3, %rax        # n * 8 (bytes per double)
    mov %rax, %r11      # r11 = n * 8
    shl $2, %rax        # n * 32 (4 arrays)
    sub %rax, %rsp
    and $-16, %rsp      # Align to 16 bytes
    
    # Set up pointers to temporary arrays
    mov %rsp, %rbx      # rbx = even_x
    mov %rbx, %r8
    add %r11, %r8       # r8 = odd_x (even_x + n*8)
    mov %r8, %r9
    add %r11, %r9       # r9 = even_y (odd_x + n*8)
    mov %r9, %r10
    add %r11, %r10      # r10 = odd_y (even_y + n*8)
    
    # Split even/odd elements
    xor %rax, %rax
.Lsplit_loop:
    cmp %r12, %rax
    jge .Lsplit_done
    
    # even_x[rax] = x[2*rax]
    mov %rax, %rcx
    shl $4, %rcx        # rcx = rax * 16 (index in doubles, 2 per complex)
    movsd (%r14, %rcx), %xmm0
    movsd 8(%r14, %rcx), %xmm1
    movsd %xmm0, (%rbx, %rcx)
    movsd %xmm1, 8(%rbx, %rcx)
    
    # odd_x[rax] = x[2*rax + 2*n] (next pair)
    mov %rax, %rcx
    shl $4, %rcx
    add $16, %rcx       # skip to x[2*rax + 2]
    movsd (%r14, %rcx), %xmm0
    movsd 8(%r14, %rcx), %xmm1
    mov %rax, %rcx
    shl $4, %rcx
    movsd %xmm0, (%r8, %rcx)
    movsd %xmm1, 8(%r8, %rcx)
    
    add $1, %rax
    jmp .Lsplit_loop
    
.Lsplit_done:
    # First recursive call: fft(n/2, tw, even_x, even_y)
    mov %r12, %rdi
    shr $1, %rdi
    mov %r13, %rsi
    mov %rbx, %rdx
    mov %r9, %rcx
    call fft
    
    # Second recursive call: fft(n/2, tw, odd_x, odd_y)
    mov %r12, %rdi
    shr $1, %rdi
    mov %r13, %rsi
    mov %r8, %rdx
    mov %r10, %rcx
    call fft
    
    # Combine results
    mov %r12, %rax
    shr $1, %rax        # rax = n/2
    xor %rbx, %rbx
    
.Lcombine_loop:
    cmp %rax, %rbx
    jge .Lcombine_done
    
    mov %rbx, %rcx
    shl $4, %rcx        # rcx = rbx * 16
    
    # Load even_y[k] and odd_y[k]
    movsd (%r9, %rcx), %xmm0    # even_y[k].real
    movsd 8(%r9, %rcx), %xmm1   # even_y[k].imag
    movsd (%r13, %rcx), %xmm2   # tw[k].real
    movsd 8(%r13, %rcx), %xmm3  # tw[k].imag
    movsd (%r10, %rcx), %xmm4   # odd_y[k].real
    movsd 8(%r10, %rcx), %xmm5  # odd_y[k].imag
    
    # Complex multiply: tw[k] * odd_y[k]
    # result.real = tw.real * odd_y.real - tw.imag * odd_y.imag
    movapd %xmm2, %xmm6
    mulsd %xmm4, %xmm6
    movapd %xmm3, %xmm7
    mulsd %xmm5, %xmm7
    subsd %xmm7, %xmm6
    
    # result.imag = tw.real * odd_y.imag + tw.imag * odd_y.real
    movapd %xmm2, %xmm7
    mulsd %xmm5, %xmm7
    movapd %xmm3, %xmm8
    mulsd %xmm4, %xmm8
    addsd %xmm8, %xmm7
    
    # y[k] = even_y[k] + product
    movapd %xmm0, %xmm8
    addsd %xmm6, %xmm8
    movapd %xmm1, %xmm9
    addsd %xmm7, %xmm9
    
    movsd %xmm8, (%r15, %rcx)
    movsd %xmm9, 8(%r15, %rcx)
    
    # y[k + n/2] = even_y[k] - product
    movapd %xmm0, %xmm8
    subsd %xmm6, %xmm8
    movapd %xmm1, %xmm9
    subsd %xmm7, %xmm9
    
    # Calculate offset for y[k + n/2]
    mov %r12, %r11
    shr $1, %r11        # r11 = n/2
    shl $4, %r11        # r11 = (n/2) * 16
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
