.globl trmm
.text
trmm:
    # rdi = m
    # rsi = n
    # xmm0 = alpha (passed in xmm0 for first double arg)
    # rdx = A
    # rcx = B
    
    # Handle edge case: m < 1 or n < 1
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
    sub $8, %rsp
    
    mov %rdi, %r12      # r12 = m
    mov %rsi, %r13      # r13 = n
    mov %rdx, %r14      # r14 = A
    mov %rcx, %r15      # r15 = B
    movsd %xmm0, (%rsp) # save alpha on stack
    
    # Process backwards: for each row i from m-1 down to 0
    # B[i,:] += sum(A[k,i] * B[k,:] for k in i+1..m-1)
    # then multiply B[i,:] by alpha
    
    mov $-1, %r8        # r8 = i = -1
    
.row_loop:
    inc %r8             # i++
    cmp %r8, %r12
    jle .rows_done      # if i >= m, done
    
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
    jge .accum_done     # if k >= m, done with accumulation
    
    # Load A[k, i] = A[k*m + i]
    mov %r10, %rax
    imul %r12, %rax     # rax = k * m
    add %r8, %rax       # rax = k * m + i
    movsd (%r14, %rax, 8), %xmm1  # xmm1 = A[k, i]
    
    # Compute B[k, :] offset and B[i, :] offset
    mov %r10, %rbx      # rbx = k
    imul %r13, %rbx     # rbx = k * n (in elements)
    shl $3, %rbx        # rbx = k * n * 8 (in bytes)
    
    mov %r8, %r11       # r11 = i
    imul %r13, %r11     # r11 = i * n (in elements)
    shl $3, %r11        # r11 = i * n * 8 (in bytes)
    
    # Loop over columns of B
    xor %rcx, %rcx      # rcx = j = 0
    
.col_accum_loop:
    cmp %rcx, %r13
    jge .col_accum_done
    
    # Compute offsets: B[i,j] and B[k,j]
    mov %rcx, %rax
    shl $3, %rax        # rax = j * 8
    
    # Load B[i,j]
    mov %r15, %rdx
    add %r11, %rdx      # rdx points to B[i, 0]
    movsd (%rdx, %rax), %xmm2  # xmm2 = B[i, j]
    
    # Load B[k,j]
    mov %r15, %r9
    add %rbx, %r9       # r9 points to B[k, 0]
    movsd (%r9, %rax), %xmm3   # xmm3 = B[k, j]
    
    # B[i,j] += A[k,i] * B[k,j]
    mulsd %xmm1, %xmm3  # xmm3 = A[k,i] * B[k,j]
    addsd %xmm3, %xmm2  # xmm2 += A[k,i] * B[k,j]
    movsd %xmm2, (%rdx, %rax)  # B[i, j] = xmm2
    
    inc %rcx
    jmp .col_accum_loop
    
.col_accum_done:
    inc %r10
    jmp .accum_loop
    
.accum_done:
.do_scale:
    # Scale B[i,:] by alpha
    mov %r8, %r11       # r11 = i
    imul %r13, %r11     # r11 = i * n (in elements)
    shl $3, %r11        # r11 = i * n * 8 (in bytes)
    
    movsd (%rsp), %xmm0  # xmm0 = alpha
    xor %rcx, %rcx      # rcx = j = 0
    
.scale_loop:
    cmp %rcx, %r13
    jge .scale_done
    
    mov %rcx, %rax
    shl $3, %rax
    
    mov %r15, %rdx
    add %r11, %rdx      # rdx points to B[i, 0]
    movsd (%rdx, %rax), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdx, %rax)
    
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
