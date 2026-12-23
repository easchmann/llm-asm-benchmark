.globl trmm
.text
trmm:
    # rdi = m
    # rsi = n
    # xmm0 = alpha (passed in xmm0 for first double arg)
    # rdx = A
    # rcx = B
    
    # Handle edge case: m < 1
    cmp $0, %rdi
    jle .done
    cmp $0, %rsi
    jle .done
    
    # Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      # r12 = m
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = B
    movsd %xmm0, -8(%rsp)  # save alpha on stack
    sub $8, %rsp
    
    # Process B column by column is inefficient
    # Better: for each row i of B (from m-1 down to 0):
    #   B[i,:] += sum(A[k,i] * B[k,:] for k in i+1..m-1)
    #   then multiply B[i,:] by alpha
    
    # Loop over rows backwards (i from m-1 down to 0)
    mov %r12, %r8       # r8 = i = m
    
.row_loop:
    dec %r8             # i--
    js .rows_done       # if i < 0, done
    
    # For row i, accumulate contributions from rows i+1..m-1
    mov %r8, %r9        # r9 = i
    inc %r9             # r9 = i+1 (start of summation)
    
    # Only do accumulation if i+1 < m
    cmp %r9, %r12
    jle .do_scale       # if i+1 >= m, skip accumulation
    
    # Accumulate: B[i,:] += sum(A[k,i] * B[k,:] for k in i+1..m-1)
    mov %r9, %r10       # r10 = k = i+1
    
.accum_loop:
    cmp %r10, %r12
    jle .accum_done     # if k >= m, done with accumulation
    
    # Load A[k, i] = A[k*m + i]
    mov %r10, %rax
    imul %r12, %rax     # rax = k * m
    add %r8, %rax       # rax = k * m + i
    movsd (%r14, %rax, 8), %xmm1  # xmm1 = A[k, i]
    
    # Add A[k,i] * B[k,:] to B[i,:]
    mov %r10, %r11      # r11 = k
    imul %r13, %r11     # r11 = k * n (B offset for row k)
    shl $3, %r11        # r11 *= 8 for bytes
    
    mov %r8, %rbx       # rbx = i
    imul %r13, %rbx     # rbx = i * n (B offset for row i)
    shl $3, %rbx        # rbx *= 8 for bytes
    
    # Loop over columns of B
    xor %rcx, %rcx      # rcx = j = 0
    
.col_accum_loop:
    cmp %rcx, %r13
    jle .col_accum_done
    
    mov %rcx, %rax
    shl $3, %rax        # rax = j * 8
    
    movsd (%r15, %rbx, 1, %rax), %xmm2  # xmm2 = B[i, j]
    movsd (%r15, %r11, 1, %rax), %xmm3  # xmm3 = B[k, j]
    
    mulsd %xmm1, %xmm3  # xmm3 = A[k,i] * B[k,j]
    addsd %xmm3, %xmm2  # xmm2 += A[k,i] * B[k,j]
    movsd %xmm2, (%r15, %rbx, 1, %rax)  # B[i, j] = xmm2
    
    inc %rcx
    jmp .col_accum_loop
    
.col_accum_done:
    inc %r10
    jmp .accum_loop
    
.accum_done:
.do_scale:
    # Scale B[i,:] by alpha
    mov %r8, %rbx       # rbx = i
    imul %r13, %rbx     # rbx = i * n
    shl $3, %rbx        # rbx *= 8
    
    movsd 8(%rsp), %xmm0  # xmm0 = alpha
    xor %rcx, %rcx      # rcx = j = 0
    
.scale_loop:
    cmp %rcx, %r13
    jle .scale_done
    
    mov %rcx, %rax
    shl $3, %rax
    
    movsd (%r15, %rbx, 1, %rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r15, %rbx, 1, %rax)
    
    inc %rcx
    jmp .scale_loop
    
.scale_done:
    jmp .row_loop
    
.rows_done:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    
.done:
    ret
