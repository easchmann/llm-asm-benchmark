.text
.globl atax

atax:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = x
    # rbx = y
    # r10 = tmp (same as r9)
    
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbx
    mov %r9, %r10
    
    # Initialize y to 0
    xorpd %xmm0, %xmm0      # xmm0 = 0.0
    xor %rcx, %rcx          # counter j = 0
    
    cmp $0, %r13
    jle .init_y_done
    
.init_y_loop:
    movsd %xmm0, (%rbx, %rcx, 8)
    add $1, %rcx
    cmp %rcx, %r13
    jl .init_y_loop
    
.init_y_done:
    # Main loop: for i = 0 to m-1
    xor %r11, %r11          # i = 0
    
.outer_loop:
    cmp %r11, %r12
    jge .outer_loop_done
    
    # Calculate tmp[i] = sum of A[i][j] * x[j] for j = 0 to n-1
    xorpd %xmm0, %xmm0      # accumulator for tmp[i]
    xor %rcx, %rcx          # j = 0
    
.tmp_sum_loop:
    cmp %rcx, %r13
    jge .tmp_sum_done
    
    # A[i][j] = A[i*n + j]
    mov %r11, %rax
    imul %r13, %rax         # i*n
    add %rcx, %rax          # i*n + j
    
    # load A[i*n+j]
    movsd (%r14, %rax, 8), %xmm1
    
    # load x[j]
    movsd (%r15, %rcx, 8), %xmm2
    
    # multiply and add
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $1, %rcx
    jmp .tmp_sum_loop
    
.tmp_sum_done:
    # Store tmp[i]
    movsd %xmm0, (%r10, %r11, 8)
    
    # Inner loop: for j = 0 to n-1, y[j] += A[i][j] * tmp[i]
    xor %rcx, %rcx          # j = 0
    
.inner_loop:
    cmp %rcx, %r13
    jge .inner_loop_done
    
    # A[i][j]
    mov %r11, %rax
    imul %r13, %rax         # i*n
    add %rcx, %rax          # i*n + j
    
    # load A[i*n+j]
    movsd (%r14, %rax, 8), %xmm1
    
    # load tmp[i]
    movsd (%r10, %r11, 8), %xmm2
    
    # multiply
    mulsd %xmm2, %xmm1
    
    # load y[j]
    movsd (%rbx, %rcx, 8), %xmm3
    
    # add and store
    addsd %xmm1, %xmm3
    movsd %xmm3, (%rbx, %rcx, 8)
    
    add $1, %rcx
    jmp .inner_loop
    
.inner_loop_done:
    add $1, %r11
    jmp .outer_loop
    
.outer_loop_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
