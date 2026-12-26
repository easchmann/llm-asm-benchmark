.globl fft

fft:
    # rdi = n, rsi = tw, rdx = x, rcx = y
    
    cmp $1, %rdi
    je .base_case
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      # n
    mov %rsi, %r13      # tw
    mov %rdx, %r14      # x
    mov %rcx, %r15      # y
    
    mov %r12, %r10
    shr $1, %r10        # n/2
    
    xor %rbx, %rbx      # k = 0
    
.k_loop:
    cmp %r12, %rbx
    jge .k_loop_end
    
    xorpd %xmm0, %xmm0  # sum.real
    xorpd %xmm1, %xmm1  # sum.imag
    
    xor %r8, %r8        # j = 0
    
.j_loop:
    cmp %r12, %r8
    jge .j_loop_end
    
    # m = (j * k) mod n
    mov %r8, %rax
    mul %rbx
    # rdx:rax = j*k
    
    mov %r12, %rcx
    div %rcx
    # rdx = m
    
    mov %rdx, %r9
    
    # Load x[j]
    lea (%r8,%r8), %rax
    movsd (%r14,%rax,8), %xmm4
    movsd 8(%r14,%rax,8), %xmm5
    
    # Get twiddle factor
    cmp %r10, %r9
    jl .direct_tw
    
    # m >= n/2: use -tw[m - n/2]
    sub %r10, %r9
    lea (%r9,%r9), %rax
    movsd (%r13,%rax,8), %xmm2
    movsd 8(%r13,%rax,8), %xmm3
    
    # Negate xmm2
    xorpd %xmm9, %xmm9
    subsd %xmm2, %xmm9
    movsd %xmm9, %xmm2
    
    # Negate xmm3
    xorpd %xmm6, %xmm6
    subsd %xmm3, %xmm6
    movsd %xmm6, %xmm3
    
    jmp .do_multiply
    
.direct_tw:
    lea (%r9,%r9), %rax
    movsd (%r13,%rax,8), %xmm2
    movsd 8(%r13,%rax,8), %xmm3
    
.do_multiply:
    # (xmm4 + i*xmm5) * (xmm2 + i*xmm3)
    # real = xmm4*xmm2 - xmm5*xmm3
    # imag = xmm4*xmm3 + xmm5*xmm2
    
    movsd %xmm4, %xmm6
    mulsd %xmm2, %xmm6
    
    movsd %xmm5, %xmm7
    mulsd %xmm3, %xmm7
    
    subsd %xmm7, %xmm6
    
    movsd %xmm4, %xmm7
    mulsd %xmm3, %xmm7
    
    movsd %xmm5, %xmm8
    mulsd %xmm2, %xmm8
    
    addsd %xmm8, %xmm7
    
    # Add to sum
    addsd %xmm6, %xmm0
    addsd %xmm7, %xmm1
    
    inc %r8
    jmp .j_loop
    
.j_loop_end:
    # Store y[k]
    lea (%rbx,%rbx), %rax
    movsd %xmm0, (%r15,%rax,8)
    movsd %xmm1, 8(%r15,%rax,8)
    
    inc %rbx
    jmp .k_loop
    
.k_loop_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    
.base_case:
    movsd 0(%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, 0(%rcx)
    movsd %xmm1, 8(%rcx)
    ret
