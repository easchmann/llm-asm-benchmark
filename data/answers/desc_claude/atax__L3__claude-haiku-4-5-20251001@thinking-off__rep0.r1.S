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
    
    pushq rbp
    movq rbp, rsp
    pushq rbx
    pushq r12
    pushq r13
    pushq r14
    pushq r15
    
    # Save arguments
    movq rdi, r12        # r12 = m
    movq rsi, r13        # r13 = n
    movq rdx, r14        # r14 = A
    movq rcx, r15        # r15 = x
    # r8 = y (already in r8)
    # r9 = tmp (already in r9)
    
    # First step: compute tmp = A * x
    # tmp[i] = sum of A[i*n + j] * x[j] for j = 0..n-1
    
    xorq r10, r10        # r10 = i (row counter)
    
.loop_rows_first:
    cmpq r10, r12        # if i >= m, done with first step
    jge .first_step_done
    
    # Compute tmp[i] = A[i*n + 0..n-1] . x[0..n-1]
    xorpd xmm0, xmm0   # xmm0 = 0.0 (accumulator)
    xorq r11, r11        # r11 = j (column counter)
    
.loop_cols_first:
    cmpq r11, r13        # if j >= n, done with this row
    jge .first_step_row_done
    
    # Load A[i*n + j]
    movq r10, rax        # rax = i
    imulq r13, rax       # rax = i * n
    addq r11, rax        # rax = i * n + j
    movsd (r14, rax, 8), xmm1  # xmm1 = A[i*n + j]
    
    # Load x[j]
    movsd (r15, r11, 8), xmm2   # xmm2 = x[j]
    
    # Multiply and accumulate
    mulsd xmm2, xmm1
    addsd xmm1, xmm0
    movsd xmm1, xmm0
    
    incq r11
    jmp .loop_cols_first
    
.first_step_row_done:
    # Store tmp[i]
    movsd xmm0, (r9, r10, 8)
    
    incq r10
    jmp .loop_rows_first
    
.first_step_done:
    # Second step: compute y = A^T * tmp
    # y[j] = sum of A[i*n + j] * tmp[i] for i = 0..m-1
    
    xorq r10, r10        # r10 = j (column counter)
    
.loop_cols_second:
    cmpq r10, r13        # if j >= n, done with second step
    jge .second_step_done
    
    # Compute y[j] = A[0..m-1][j] . tmp[0..m-1]
    xorpd xmm0, xmm0   # xmm0 = 0.0 (accumulator)
    xorq r11, r11        # r11 = i (row counter)
    
.loop_rows_second:
    cmpq r11, r12        # if i >= m, done with this column
    jge .second_step_col_done
    
    # Load A[i*n + j]
    movq r11, rax        # rax = i
    imulq r13, rax       # rax = i * n
    addq r10, rax        # rax = i * n + j
    movsd (r14, rax, 8), xmm1   # xmm1 = A[i*n + j]
    
    # Load tmp[i]
    movsd (r9, r11, 8), xmm2    # xmm2 = tmp[i]
    
    # Multiply and accumulate
    mulsd xmm2, xmm1
    addsd xmm1, xmm0
    movsd xmm1, xmm0
    
    incq r11
    jmp .loop_rows_second
    
.second_step_col_done:
    # Store y[j]
    movsd xmm0, (r8, r10, 8)
    
    incq r10
    jmp .loop_cols_second
    
.second_step_done:
    popq r15
    popq r14
    popq r13
    popq r12
    popq rbx
    popq rbp
    ret
