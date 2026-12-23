.section .text
.globl atax

atax:
    # rdi = m (number of rows)
    # rsi = n (number of columns)
    # rdx = A (m x n matrix, row-major)
    # rcx = x (vector of length n)
    # r8 = y (vector of length n, output)
    # r9 = tmp (vector of length m, scratch)
    
    # Step 1: Compute tmp = A * x
    # For each row i: tmp[i] = sum of A[i*n + j] * x[j] for j = 0..n-1
    
    xorq %rax, %rax        # i = 0 (row counter)
    
.loop_i_tmp:
    cmpq %rdi, %rax        # if i >= m, done with step 1
    jge .step2
    
    xorpd %xmm0, %xmm0    # sum = 0.0 (accumulator for tmp[i])
    xorq %r10, %r10        # j = 0 (column counter)
    
.loop_j_tmp:
    cmpq %rsi, %r10        # if j >= n, done with this row
    jge .done_j_tmp
    
    # Calculate index: i*n + j
    movq %rax, %r11
    imulq %rsi, %r11       # r11 = i*n
    addq %r10, %r11        # r11 = i*n + j
    
    # tmp[i] += A[i*n + j] * x[j]
    movsd (%rdx, %r11, 8), %xmm1   # xmm1 = A[i*n + j]
    movsd (%rcx, %r10, 8), %xmm2   # xmm2 = x[j]
    mulsd %xmm2, %xmm1            # xmm1 = A[i*n + j] * x[j]
    addsd %xmm1, %xmm0            # accumulate
    
    incq %r10
    jmp .loop_j_tmp
    
.done_j_tmp:
    movsd %xmm0, (%r9, %rax, 8)   # tmp[i] = accumulated sum
    incq %rax
    jmp .loop_i_tmp
    
.step2:
    # Step 2: Compute y = A^T * tmp
    # For each column j: y[j] = sum of A[i*n + j] * tmp[i] for i = 0..m-1
    
    xorq %rax, %rax        # j = 0 (column counter)
    
.loop_j_y:
    cmpq %rsi, %rax        # if j >= n, done
    jge .done
    
    xorpd %xmm0, %xmm0    # sum = 0.0 (accumulator for y[j])
    xorq %r10, %r10        # i = 0 (row counter)
    
.loop_i_y:
    cmpq %rdi, %r10        # if i >= m, done with this column
    jge .done_i_y
    
    # Calculate index: i*n + j
    movq %r10, %r11
    imulq %rsi, %r11       # r11 = i*n
    addq %rax, %r11        # r11 = i*n + j
    
    # y[j] += A[i*n + j] * tmp[i]
    movsd (%rdx, %r11, 8), %xmm1   # xmm1 = A[i*n + j]
    movsd (%r9, %r10, 8), %xmm2    # xmm2 = tmp[i]
    mulsd %xmm2, %xmm1            # xmm1 = A[i*n + j] * tmp[i]
    addsd %xmm1, %xmm0            # accumulate
    
    incq %r10
    jmp .loop_i_y
    
.done_i_y:
    movsd %xmm0, (%r8, %rax, 8)   # y[j] = accumulated sum
    incq %rax
    jmp .loop_j_y
    
.done:
    ret
