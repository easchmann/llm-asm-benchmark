.globl atax
.text
atax:
    # Arguments (System V AMD64 ABI):
    # rdi = m
    # rsi = n
    # rdx = A (pointer to m x n matrix, row-major)
    # rcx = x (pointer to vector of length n)
    # r8  = y (pointer to vector of length m, output)
    # r9  = tmp (pointer to vector of length m, scratch)
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save arguments
    mov r12, rdi        # r12 = m
    mov r13, rsi        # r13 = n
    mov r14, rdx        # r14 = A
    mov r15, rcx        # r15 = x
    # r8 = y (already in r8)
    # r9 = tmp (already in r9)
    
    # First step: compute tmp = A * x
    # tmp[i] = sum of A[i*n + j] * x[j] for j = 0..n-1
    
    xor r10, r10        # r10 = i (row counter)
    
.loop_rows_first:
    cmp r10, r12        # if i >= m, done with first step
    jge .first_step_done
    
    # Compute tmp[i] = A[i*n + 0..n-1] . x[0..n-1]
    xorpd xmm0, xmm0   # xmm0 = 0.0 (accumulator)
    xor r11, r11        # r11 = j (column counter)
    
.loop_cols_first:
    cmp r11, r13        # if j >= n, done with this row
    jge .first_step_row_done
    
    # Load A[i*n + j]
    mov rax, r10        # rax = i
    imul rax, r13       # rax = i * n
    add rax, r11        # rax = i * n + j
    movsd xmm1, [r14 + rax*8]  # xmm1 = A[i*n + j]
    
    # Load x[j]
    movsd xmm2, [r15 + r11*8]   # xmm2 = x[j]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp .loop_cols_first
    
.first_step_row_done:
    # Store tmp[i]
    movsd [r9 + r10*8], xmm0
    
    inc r10
    jmp .loop_rows_first
    
.first_step_done:
    # Second step: compute y = A^T * tmp
    # y[j] = sum of A[i*n + j] * tmp[i] for i = 0..m-1
    
    xor r10, r10        # r10 = j (column counter)
    
.loop_cols_second:
    cmp r10, r13        # if j >= n, done with second step
    jge .second_step_done
    
    # Compute y[j] = A[0..m-1][j] . tmp[0..m-1]
    xorpd xmm0, xmm0   # xmm0 = 0.0 (accumulator)
    xor r11, r11        # r11 = i (row counter)
    
.loop_rows_second:
    cmp r11, r12        # if i >= m, done with this column
    jge .second_step_col_done
    
    # Load A[i*n + j]
    mov rax, r11        # rax = i
    imul rax, r13       # rax = i * n
    add rax, r10        # rax = i * n + j
    movsd xmm1, [r14 + rax*8]   # xmm1 = A[i*n + j]
    
    # Load tmp[i]
    movsd xmm2, [r9 + r11*8]    # xmm2 = tmp[i]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2
    addsd xmm0, xmm1
    
    inc r11
    jmp .loop_rows_second
    
.second_step_col_done:
    # Store y[j]
    movsd [r8 + r10*8], xmm0
    
    inc r10
    jmp .loop_cols_second
    
.second_step_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
