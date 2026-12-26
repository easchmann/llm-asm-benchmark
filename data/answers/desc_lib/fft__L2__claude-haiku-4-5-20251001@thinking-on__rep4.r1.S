.globl fft
fft:
    # rdi = n, rsi = tw, rdx = x, rcx = y
    
    cmp $1, %rdi
    je .base_case
    
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = tw
    mov %rdx, %r14          # r14 = x
    mov %rcx, %r15          # r15 = y
    
    mov %r12, %r11
    shr $1, %r11            # r11 = n/2
    
    # Initialize output to zero
    xor %rax, %rax
    mov %r12, %r10
    shl $1, %r10            # r10 = 2*n
.zero_loop:
    cmp %r10, %rax
    jge .k_loop_start
    pxor %xmm0, %xmm0
    movsd %xmm0, (%r15, %rax, 8)
    addq $1, %rax
    jmp .zero_loop
    
.k_loop_start:
    xor %rbx, %rbx          # rbx = k
    
.k_loop:
    cmp %r12, %rbx
    jge .done
    
    xor %r8, %r8            # r8 = j
    
.j_loop:
    cmp %r12, %r8
    jge .k_next
    
    # Compute m = (j * k) % n
    mov %r8, %rax
    xor %rdx, %rdx
    mul %rbx                # rdx:rax = j * k
    div %r12                # rdx = (j*k) % n
    mov %rdx, %r9           # r9 = m
    
    # Load x[j]
    mov %r8, %rax
    shl $4, %rax            # offset = 16*j (2 doubles)
    movsd (%r14, %rax), %xmm0   # x_real
    movsd 8(%r14, %rax), %xmm1  # x_imag
    
    # Load twiddle factor: if m < n/2 use tw[m], else use -tw[m-n/2]
    cmp %r11, %r9
    jl .first_half
    
    sub %r11, %r9
    mov %r9, %rax
    shl $4, %rax
    movsd (%r13, %rax), %xmm2
    movsd 8(%r13, %rax), %xmm3
    # Negate: tw_real = -tw_real, tw_imag = -tw_imag
    pxor %xmm7, %xmm7
    subsd %xmm2, %xmm7
    movsd %xmm7, %xmm2
    pxor %xmm7, %xmm7
    subsd %xmm3, %xmm7
    movsd %xmm7, %xmm3
    jmp .tw_ready
    
.first_half:
    mov %r9, %rax
    shl $4, %rax
    movsd (%r13, %rax), %xmm2
    movsd 8(%r13, %rax), %xmm3
    
.tw_ready:
    # Complex multiply: (x_real + i*x_imag) * (tw_real + i*tw_imag)
    # result_real = x_real*tw_real - x_imag*tw_imag
    # result_imag = x_real*tw_imag + x_imag*tw_real
    
    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4      # x_real * tw_real
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5      # x_imag * tw_imag
    subsd %xmm5, %xmm4      # real part
    
    movsd %xmm0, %xmm5
    mulsd %xmm3, %xmm5      # x_real * tw_imag
    movsd %xmm1, %xmm6
    mulsd %xmm2, %xmm6      # x_imag * tw_real
    addsd %xmm6, %xmm5      # imag part
    
    # Add to y[k]
    mov %rbx, %rax
    shl $4, %rax
    movsd (%r15, %rax), %xmm6
    addsd %xmm4, %xmm6
    movsd %xmm6, (%r15, %rax)
    
    movsd 8(%r15, %rax), %xmm6
    addsd %xmm5, %xmm6
    movsd %xmm6, 8(%r15, %rax)
    
    addq $1, %r8
    jmp .j_loop
    
.k_next:
    addq $1, %rbx
    jmp .k_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    
.base_case:
    # n == 1, just copy x to y
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    ret
