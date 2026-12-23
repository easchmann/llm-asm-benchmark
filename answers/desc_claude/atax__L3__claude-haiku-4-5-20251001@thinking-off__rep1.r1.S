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
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments
    movq %rdi, %r12        # r12 = m
    movq %rsi, %r13        # r13 = n
    movq %rdx, %r14        # r14 = A
    movq %rcx, %r15        # r15 = x
    # r8 = y (already set)
    # r9 = tmp (already set)
    
    # Step 1: Compute tmp = A * x
    # tmp[i] = sum over j of A[i*n + j] * x[j]
    
    xorq %r10, %r10        # r10 = i (row index)
    
.loop_tmp_rows:
    cmpq %r12, %r10        # if i >= m, done with tmp computation
    jge .tmp_done
    
    # Compute tmp[i] = sum of A[i*n + j] * x[j] for j = 0..n-1
    xorpd %xmm0, %xmm0    # accumulator for dot product
    xorq %r11, %r11        # r11 = j (column index)
    
.loop_tmp_cols:
    cmpq %r13, %r11        # if j >= n, done with this row
    jge .tmp_row_done
    
    # Load A[i*n + j]
    movq %r10, %rax        # rax = i
    imulq %r13, %rax       # rax = i * n
    addq %r11, %rax        # rax = i * n + j
    movsd (%r14,%rax,8), %xmm1  # xmm1 = A[i*n + j]
    
    # Load x[j]
    movsd (%r15,%r11,8), %xmm2  # xmm2 = x[j]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1    # xmm1 = A[i*n + j] * x[j]
    addsd %xmm1, %xmm0    # xmm0 += xmm1
    
    incq %r11
    jmp .loop_tmp_cols
    
.tmp_row_done:
    # Store tmp[i]
    movsd %xmm0, (%r9,%r10,8)
    
    incq %r10
    jmp .loop_tmp_rows
    
.tmp_done:
    # Step 2: Compute y = A^T * tmp
    # y[j] = sum over i of A[i*n + j] * tmp[i]
    
    xorq %r10, %r10        # r10 = j (column index)
    
.loop_y_cols:
    cmpq %r13, %r10        # if j >= n, done
    jge .y_done
    
    # Compute y[j] = sum of A[i*n + j] * tmp[i] for i = 0..m-1
    xorpd %xmm0, %xmm0    # accumulator for dot product
    xorq %r11, %r11        # r11 = i (row index)
    
.loop_y_rows:
    cmpq %r12, %r11        # if i >= m, done with this column
    jge .y_col_done
    
    # Load A[i*n + j]
    movq %r11, %rax        # rax = i
    imulq %r13, %rax       # rax = i * n
    addq %r10, %rax        # rax = i * n + j
    movsd (%r14,%rax,8), %xmm1  # xmm1 = A[i*n + j]
    
    # Load tmp[i]
    movsd (%r9,%r11,8), %xmm2   # xmm2 = tmp[i]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1    # xmm1 = A[i*n + j] * tmp[i]
    addsd %xmm1, %xmm0    # xmm0 += xmm1
    
    incq %r11
    jmp .loop_y_rows
    
.y_col_done:
    # Store y[j]
    movsd %xmm0, (%r8,%r10,8)
    
    incq %r10
    jmp .loop_y_cols
    
.y_done:
    # Restore registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
