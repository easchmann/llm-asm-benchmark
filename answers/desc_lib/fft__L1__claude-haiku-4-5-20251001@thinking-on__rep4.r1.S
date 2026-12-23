.globl fft

fft:
    # rdi = n, rsi = tw, rdx = x, rcx = y
    # Save callee-saved registers we'll use
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Handle special case n=1
    cmp $1, %rdi
    je .case_n1
    
    # Save arguments in callee-saved registers
    mov %rdi, %r12      # n
    mov %rsi, %r13      # tw
    mov %rdx, %r14      # x
    mov %rcx, %r15      # y
    mov %rdi, %r11      # n/2
    shr $1, %r11
    
    # k loop: for each output index
    xor %r8, %r8        # k = 0
.k_loop:
    cmp %r12, %r8       # Compare k >= n
    jge .k_loop_end
    
    # Initialize y[k] = 0 + 0i
    xorpd %xmm0, %xmm0  # y_real accumulator
    xorpd %xmm1, %xmm1  # y_imag accumulator
    
    # j loop: for each input index
    xor %r9, %r9        # j = 0
.j_loop:
    cmp %r12, %r9       # Compare j >= n
    jge .j_loop_end
    
    # Compute m = (j*k) mod n
    mov %r8, %rax       # k
    mulq %r9            # rax*r9 -> rdx:rax
    divq %r12           # (rdx:rax) / r12, remainder in rdx
    mov %rdx, %r10      # m
    
    # Load twiddle factor w(m)
    # Check if m < n/2
    cmp %r10, %r11
    jg .w_positive
    
    # m >= n/2: w(m) = -tw[m - n/2]
    mov %r10, %rbx
    sub %r11, %rbx      # rbx = m - n/2
    mov %rbx, %rax
    shl $4, %rax        # offset = 16 * (m - n/2)
    movsd (%r13,%rax), %xmm2    # w_real
    movsd 8(%r13,%rax), %xmm3   # w_imag
    
    # Negate to get -tw[m - n/2]
    xorpd %xmm4, %xmm4
    subsd %xmm2, %xmm4
    movsd %xmm4, %xmm2
    xorpd %xmm4, %xmm4
    subsd %xmm3, %xmm4
    movsd %xmm4, %xmm3
    jmp .w_ready
    
.w_positive:
    # m < n/2: w(m) = tw[m]
    mov %r10, %rax
    shl $4, %rax        # offset = 16 * m
    movsd (%r13,%rax), %xmm2    # w_real
    movsd 8(%r13,%rax), %xmm3   # w_imag
    
.w_ready:
    # Load x[j]
    mov %r9, %rax
    shl $4, %rax        # offset = 16 * j
    movsd (%r14,%rax), %xmm4    # x_real
    movsd 8(%r14,%rax), %xmm5   # x_imag
    
    # Complex multiplication: x[j] * w(m)
    # (x_real + x_imag*i) * (w_real + w_imag*i)
    # = (x_real*w_real - x_imag*w_imag) + (x_real*w_imag + x_imag*w_real)*i
    
    # prod_real = x_real*w_real - x_imag*w_imag
    movsd %xmm4, %xmm6
    movsd %xmm5, %xmm7
    mulsd %xmm2, %xmm6
    mulsd %xmm3, %xmm7
    subsd %xmm7, %xmm6
    
    # prod_imag = x_real*w_imag + x_imag*w_real
    movsd %xmm4, %xmm7
    movsd %xmm5, %xmm8
    mulsd %xmm3, %xmm7
    mulsd %xmm2, %xmm8
    addsd %xmm8, %xmm7
    
    # Add to accumulator
    addsd %xmm6, %xmm0
    addsd %xmm7, %xmm1
    
    inc %r9
    jmp .j_loop
    
.j_loop_end:
    # Store y[k]
    mov %r8, %rax
    shl $4, %rax        # offset = 16 * k
    movsd %xmm0, (%r15,%rax)
    movsd %xmm1, 8(%r15,%rax)
    
    inc %r8
    jmp .k_loop
    
.k_loop_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    
.case_n1:
    # For n=1: y[0] = x[0] * 1 = x[0]
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
