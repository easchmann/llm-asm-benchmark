.globl atax

atax:
    # Arguments (System V x86-64 calling convention):
    # rdi = m
    # rsi = n
    # rdx = A (pointer to double array)
    # rcx = x (pointer to double array)
    # r8  = y (pointer to double array)
    # r9  = tmp (pointer to double array)
    
    # Save registers we'll use
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Check if n or m is 0
    cmp $0, %rsi
    jle .done
    cmp $0, %rdi
    jle .done
    
    # Initialize y to 0.0
    xor %rax, %rax          # counter for j
    xorpd %xmm0, %xmm0     # 0.0 in xmm0
    
.init_y:
    cmp %rax, %rsi
    jge .init_y_done
    movsd %xmm0, (%r8, %rax, 8)
    add $1, %rax
    jmp .init_y
    
.init_y_done:
    # Now iterate over i from 0 to m-1
    xor %r10, %r10          # i = 0
    
.outer_loop:
    cmp %r10, %rdi
    jge .done
    
    # Initialize tmp[i] = 0.0
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r9, %r10, 8)
    
    # Inner loop 1: tmp[i] += A[i*n + j] * x[j] for j=0..n-1
    xor %r11, %r11          # j = 0
    xorpd %xmm1, %xmm1     # accumulator for tmp[i]
    
.inner1_loop:
    cmp %r11, %rsi
    jge .inner1_done
    
    # Calculate A[i*n + j]
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    
    # Load A[i*n + j]
    movsd (%rdx, %rax, 8), %xmm2
    
    # Load x[j]
    movsd (%rcx, %r11, 8), %xmm3
    
    # Multiply and accumulate
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    add $1, %r11
    jmp .inner1_loop
    
.inner1_done:
    # Store tmp[i]
    movsd %xmm1, (%r9, %r10, 8)
    
    # Inner loop 2: y[j] += A[i*n + j] * tmp[i] for j=0..n-1
    xor %r11, %r11          # j = 0
    
    # Load tmp[i] once
    movsd (%r9, %r10, 8), %xmm1
    
.inner2_loop:
    cmp %r11, %rsi
    jge .inner2_done
    
    # Calculate A[i*n + j]
    mov %r10, %rax
    imul %rsi, %rax
    add %r11, %rax
    
    # Load A[i*n + j]
    movsd (%rdx, %rax, 8), %xmm2
    
    # Load y[j]
    movsd (%r8, %r11, 8), %xmm3
    
    # Multiply A[i*n + j] by tmp[i]
    mulsd %xmm1, %xmm2
    
    # Add to y[j]
    addsd %xmm2, %xmm3
    
    # Store y[j]
    movsd %xmm3, (%r8, %r11, 8)
    
    add $1, %r11
    jmp .inner2_loop
    
.inner2_done:
    add $1, %r10
    jmp .outer_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
