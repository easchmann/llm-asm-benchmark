.globl spmv
.type spmv, @function
spmv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Parameters from System V calling convention:
    # rdi = nrows
    # rsi = ncols
    # rdx = rowptr
    # rcx = col
    # r8 = val
    # r9 = x
    # 8(%rbp) = y
    
    mov 8(%rbp), %r10       # r10 = y
    mov %rdi, %r11          # r11 = nrows
    mov %rdx, %r12          # r12 = rowptr
    mov %rcx, %r13          # r13 = col
    mov %r8, %r14           # r14 = val
    mov %r9, %r15           # r15 = x
    
    test %r11, %r11
    jle .Ldone
    
    xor %rbx, %rbx          # rbx = row index
    
.Lrow_loop:
    cmp %rbx, %r11
    jle .Ldone
    
    # Load rowptr[i] and rowptr[i+1]
    mov (%r12,%rbx,8), %rax     # rax = rowptr[i]
    mov 8(%r12,%rbx,8), %rcx    # rcx = rowptr[i+1]
    
    # Initialize sum to 0.0
    xorpd %xmm0, %xmm0
    
    # Check if row is empty
    cmp %rax, %rcx
    jle .Lrow_sum_done
    
    # r8 will be our element index
    mov %rax, %r8
    
.Lelement_loop:
    cmp %r8, %rcx
    jle .Lrow_sum_done
    
    # Load col[k] into rax
    mov (%r13,%r8,8), %rax
    # Load val[k] into xmm1
    movsd (%r14,%r8,8), %xmm1
    # Load x[col[k]] into xmm2
    movsd (%r15,%rax,8), %xmm2
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r8
    jmp .Lelement_loop
    
.Lrow_sum_done:
    # Store y[i]
    movsd %xmm0, (%r10,%rbx,8)
    
    inc %rbx
    jmp .Lrow_loop
    
.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
