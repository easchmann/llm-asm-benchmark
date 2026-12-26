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
    sub $32, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # r12 = m
    mov %rsi, %r13          # r13 = n
    mov %rdx, %r14          # r14 = A
    mov %rcx, %r15          # r15 = x
    mov %r8, %rbx           # rbx = y
    mov %r9, %r10           # r10 = tmp
    
    # Initialize y to 0.0
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rcx, %rcx          # j = 0
    
    cmp $0, %r13
    jle .init_y_done
    
.init_y_loop:
    cmp %rcx, %r13
    jge .init_y_done
    
    movsd %xmm0, (%rbx, %rcx, 8)
    add $1, %rcx
    jmp .init_y_loop
    
.init_y_done:
    # Main loop: for i = 0 to m-1
    xor %r11, %r11          # i = 0
    
.outer_loop:
    cmp %r11, %r12
    jge .outer_loop_done
    
    # Calculate tmp[i] = sum of A[i][j] * x[j] for j = 0 to n-1
    vxorpd %ymm0, %ymm0, %ymm0
    xorpd %xmm0, %xmm0      # accumulator for tmp[i]
    xor %rcx, %rcx          # j = 0
    
.tmp_sum_loop:
    cmp %rcx, %r13
    jge .tmp_sum_done
    
    # Calculate offset: i*n + j
    mov %r11, %rax
    imul %r13, %rax         # rax = i*n
    add %rcx, %rax          # rax = i*n + j
    shl $3, %rax            # rax = (i*n + j) * 8
    
    movsd (%r14, %rax), %xmm1    # load A[i*n+j]
    movsd (%r15, %rcx, 8), %xmm2 # load x[j]
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    add $1, %rcx
    jmp .tmp_sum_loop
    
.tmp_sum_done:
    # Store tmp[i]
    mov %r11, %rax
    shl $3, %rax             # rax = i * 8
    movsd %xmm0, (%r10, %rax)
    
    # Inner loop: for j = 0 to n-1, y[j] += A[i][j] * tmp[i]
    xor %rcx, %rcx          # j = 0
    
.inner_loop:
    cmp %rcx, %r13
    jge .inner_loop_done
    
    # Calculate offset: i*n + j
    mov %r11, %rax
    imul %r13, %rax         # rax = i*n
    add %rcx, %rax          # rax = i*n + j
    shl $3, %rax            # rax = (i*n + j) * 8
    
    movsd (%r14, %rax), %xmm1    # load A[i*n+j]
    
    mov %r11, %rax
    shl $3, %rax
    movsd (%r10, %rax), %xmm2    # load tmp[i]
    
    mulsd %xmm2, %xmm1
    
    movsd (%rbx, %rcx, 8), %xmm3 # load y[j]
    addsd %xmm1, %xmm3
    movsd %xmm3, (%rbx, %rcx, 8) # store y[j]
    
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
    add $32, %rsp
    pop %rbp
    ret
