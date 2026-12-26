.globl atax

atax:
    # Arguments (System V x86-64 calling convention):
    # rdi = m
    # rsi = n
    # rdx = A (pointer to double array)
    # rcx = x (pointer to double array)
    # r8  = y (pointer to double array)
    # r9  = tmp (pointer to double array)
    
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
    xorpd %xmm0, %xmm0     # 0.0 in xmm0
    xor %rax, %rax          # counter for j
    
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
    
    # Inner loop 1: compute tmp[i] = sum of A[i*n + j] * x[j] for j=0..n-1
    xorpd %xmm1, %xmm1     # accumulator for tmp[i] = 0.0
    xor %r11, %r11          # j = 0
    
.inner1_loop:
    cmp %r11, %rsi
    jge .inner1_done
    
    # Calculate offset: i*n + j
    mov %r10, %rax
    imul %rsi, %rax         # rax = i * n
    add %r11, %rax          # rax = i * n + j
    
    # Load A[i*n + j] and x[j]
    movsd (%rdx, %rax, 8), %xmm2    # xmm2 = A[i*n + j]
    movsd (%rcx, %r11, 8), %xmm3    # xmm3 = x[j]
    
    # Multiply and accumulate
    mulsd %xmm3, %xmm2     # xmm2 = A[i*n + j] * x[j]
    addsd %xmm2, %xmm1     # xmm1 += xmm2
    
    add $1, %r11
    jmp .inner1_loop
    
.inner1_done:
    # Store tmp[i] = xmm1
    movsd %xmm1, (%r9, %r10, 8)
    
    # Inner loop 2: y[j] += A[i*n + j] * tmp[i] for j=0..n-1
    xor %r11, %r11          # j = 0
    
.inner2_loop:
    cmp %r11, %rsi
    jge .inner2_done
    
    # Calculate offset: i*n + j
    mov %r10, %rax
    imul %rsi, %rax         # rax = i * n
    add %r11, %rax          # rax = i * n + j
    
    # Load A[i*n + j], tmp[i], and y[j]
    movsd (%rdx, %rax, 8), %xmm2    # xmm2 = A[i*n + j]
    movsd (%r9, %r10, 8), %xmm3     # xmm3 = tmp[i]
    movsd (%r8, %r11, 8), %xmm4     # xmm4 = y[j]
    
    # Multiply and accumulate
    mulsd %xmm3, %xmm2     # xmm2 = A[i*n + j] * tmp[i]
    addsd %xmm2, %xmm4     # xmm4 += xmm2
    
    # Store y[j]
    movsd %xmm4, (%r8, %r11, 8)
    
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
