.globl trmm
trmm:
    # Arguments (System V x86-64 calling convention):
    # rdi = m (number of rows in A and B)
    # rsi = n (number of columns in B)
    # xmm0 = alpha (scalar multiplier)
    # rdx = A (pointer to m x m matrix, row-major, unit lower triangular)
    # rcx = B (pointer to m x n matrix, row-major)
    
    # Quick exit if m or n is 0
    test %rdi, %rdi
    jz .Ldone
    test %rsi, %rsi
    jz .Ldone
    
    # Loop variables:
    # r8 = i (outer loop: rows of B)
    # r9 = j (middle loop: columns of B)
    # r10 = k (inner loop: rows used in summation)
    # r11 = temporary for index calculations
    
    xor %r8, %r8  # i = 0
    
.Li:
    cmp %rdi, %r8  # if i >= m, we're done
    jge .Ldone
    
    xor %r9, %r9  # j = 0
    
.Lj:
    cmp %rsi, %r9  # if j >= n, move to next i
    jge .Lnext_i
    
    # Calculate linear index of B[i][j] in row-major order: i*n + j
    mov %r8, %r10
    imul %rsi, %r10  # r10 = i * n
    add %r9, %r10    # r10 = i*n + j
    
    # Load B[i][j] into xmm1
    movsd (%rcx, %r10, 8), %xmm1
    
    # Initialize sum to 0
    xorpd %xmm2, %xmm2
    
    # Inner loop: k from i+1 to m-1
    mov %r8, %r10
    inc %r10  # k = i+1
    
.Lk:
    cmp %rdi, %r10  # if k >= m, done with inner loop
    jge .Lsum_done
    
    # Load A[k][i]: linear index is k*m + i
    mov %r10, %r11
    imul %rdi, %r11  # r11 = k * m
    add %r8, %r11    # r11 = k*m + i
    movsd (%rdx, %r11, 8), %xmm3  # xmm3 = A[k][i]
    
    # Load B[k][j]: linear index is k*n + j
    mov %r10, %r11
    imul %rsi, %r11  # r11 = k * n
    add %r9, %r11    # r11 = k*n + j
    movsd (%rcx, %r11, 8), %xmm4  # xmm4 = B[k][j]
    
    # sum += A[k][i] * B[k][j]
    mulsd %xmm4, %xmm3  # xmm3 = A[k][i] * B[k][j]
    addsd %xmm3, %xmm2  # xmm2 += xmm3
    
    inc %r10  # k++
    jmp .Lk
    
.Lsum_done:
    # B[i][j] = alpha * (B[i][j] + sum)
    addsd %xmm2, %xmm1  # xmm1 = B[i][j] + sum
    mulsd %xmm0, %xmm1  # xmm1 = alpha * (B[i][j] + sum)
    
    # Calculate linear index of B[i][j] again
    mov %r8, %r10
    imul %rsi, %r10  # r10 = i * n
    add %r9, %r10    # r10 = i*n + j
    
    # Store result back to B[i][j]
    movsd %xmm1, (%rcx, %r10, 8)
    
    inc %r9  # j++
    jmp .Lj
    
.Lnext_i:
    inc %r8  # i++
    jmp .Li
    
.Ldone:
    ret
