.globl atax
.text
.align 16
atax:
    # Arguments:
    # rdi = m (number of rows in A)
    # rsi = n (number of columns in A)
    # rdx = A (m x n matrix, row-major)
    # rcx = x (vector of size n)
    # r8 = y (vector of size n, output)
    # r9 = tmp (vector of size m, scratch)
    
    # We need to compute:
    # 1. tmp = A * x  (result is m-element vector)
    # 2. y = A^T * tmp (result is n-element vector)
    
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
    # r8 = y (already set)
    # r9 = tmp (already set)
    
    # Step 1: Compute tmp = A * x
    # tmp[i] = sum over j of A[i*n + j] * x[j]
    
    xor r10, r10        # r10 = i (row index)
    
.loop_tmp_rows:
    cmp r10, r12        # if i >= m, done with tmp computation
    jge .tmp_done
    
    # Compute tmp[i] = sum of A[i*n + j] * x[j] for j = 0..n-1
    xorpd xmm0, xmm0   # accumulator for dot product
    xor r11, r11        # r11 = j (column index)
    
.loop_tmp_cols:
    cmp r11, r13        # if j >= n, done with this row
    jge .tmp_row_done
    
    # Load A[i*n + j]
    mov rax, r10        # rax = i
    imul rax, r13       # rax = i * n
    add rax, r11        # rax = i * n + j
    movsd xmm1, [r14 + rax*8]  # xmm1 = A[i*n + j]
    
    # Load x[j]
    movsd xmm2, [r15 + r11*8]  # xmm2 = x[j]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2   # xmm1 = A[i*n + j] * x[j]
    addsd xmm0, xmm1   # xmm0 += xmm1
    
    inc r11
    jmp .loop_tmp_cols
    
.tmp_row_done:
    # Store tmp[i]
    movsd [r9 + r10*8], xmm0
    
    inc r10
    jmp .loop_tmp_rows
    
.tmp_done:
    # Step 2: Compute y = A^T * tmp
    # y[j] = sum over i of A[i*n + j] * tmp[i]
    
    xor r10, r10        # r10 = j (column index)
    
.loop_y_cols:
    cmp r10, r13        # if j >= n, done
    jge .y_done
    
    # Compute y[j] = sum of A[i*n + j] * tmp[i] for i = 0..m-1
    xorpd xmm0, xmm0   # accumulator for dot product
    xor r11, r11        # r11 = i (row index)
    
.loop_y_rows:
    cmp r11, r12        # if i >= m, done with this column
    jge .y_col_done
    
    # Load A[i*n + j]
    mov rax, r11        # rax = i
    imul rax, r13       # rax = i * n
    add rax, r10        # rax = i * n + j
    movsd xmm1, [r14 + rax*8]  # xmm1 = A[i*n + j]
    
    # Load tmp[i]
    movsd xmm2, [r9 + r11*8]   # xmm2 = tmp[i]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2   # xmm1 = A[i*n + j] * tmp[i]
    addsd xmm0, xmm1   # xmm0 += xmm1
    
    inc r11
    jmp .loop_y_rows
    
.y_col_done:
    # Store y[j]
    movsd [r8 + r10*8], xmm0
    
    inc r10
    jmp .loop_y_cols
    
.y_done:
    # Restore registers and return
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
