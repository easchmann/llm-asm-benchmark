.globl cholesky
.type cholesky, @function

cholesky:
    # Arguments:
    # rdi = n
    # rsi = A (pointer to matrix)
    
    # Return value: 0 if success, j+1 if failure at column j
    
    # We need to preserve: rbp, rbx, r12, r13, r14, r15
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      # r12 = n
    mov %rsi, %r13      # r13 = A
    
    # Check if n < 1
    cmp $0, %r12
    jle .success
    
    xor %r14, %r14      # r14 = j (column index)
    
.column_loop:
    cmp %r14, %r12
    jle .success
    
    # Compute d = A[j][j] - sum of A[j][k]^2 for k = 0..j-1
    mov %r14, %rax
    imul %r12, %rax     # rax = j * n
    add %r14, %rax      # rax = j*n + j (index of A[j][j])
    
    movsd (%r13,%rax,8), %xmm0  # xmm0 = A[j][j]
    xorpd %xmm1, %xmm1          # xmm1 = 0.0 (accumulator for sum)
    
    # Sum loop: k from 0 to j-1
    xor %r15, %r15      # r15 = k
    
.sum_diagonal_loop:
    cmp %r15, %r14
    jle .sum_diagonal_done
    
    mov %r14, %rax
    imul %r12, %rax     # rax = j * n
    add %r15, %rax      # rax = j*n + k (index of A[j][k])
    
    movsd (%r13,%rax,8), %xmm2  # xmm2 = A[j][k]
    mulsd %xmm2, %xmm2          # xmm2 = A[j][k]^2
    addsd %xmm2, %xmm1          # xmm1 += A[j][k]^2
    
    inc %r15
    jmp .sum_diagonal_loop
    
.sum_diagonal_done:
    subsd %xmm1, %xmm0  # xmm0 = d = A[j][j] - sum
    
    # Check if d > 0
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0
    jbe .failure        # if d <= 0, return j+1
    
    # Compute sqrt(d)
    sqrtsd %xmm0, %xmm0
    
    # Store A[j][j] = sqrt(d)
    mov %r14, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm0, (%r13,%rax,8)
    
    movsd %xmm0, %xmm3  # xmm3 = A[j][j] = sqrt(d)
    
    # Process rows i from j+1 to n-1
    mov %r14, %rbx
    inc %rbx            # rbx = i = j+1
    
.row_loop:
    cmp %rbx, %r12
    jle .row_loop_done
    
    # Compute A[i][j] = (A[i][j] - sum of A[i][k]*A[j][k] for k=0..j-1) / A[j][j]
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r14, %rax      # rax = i*n + j (index of A[i][j])
    
    movsd (%r13,%rax,8), %xmm0  # xmm0 = A[i][j]
    xorpd %xmm1, %xmm1          # xmm1 = 0.0 (accumulator for sum)
    
    # Sum loop: k from 0 to j-1
    xor %r15, %r15      # r15 = k
    
.sum_row_loop:
    cmp %r15, %r14
    jle .sum_row_done
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r15, %rax      # rax = i*n + k (index of A[i][k])
    movsd (%r13,%rax,8), %xmm4  # xmm4 = A[i][k]
    
    mov %r14, %rax
    imul %r12, %rax
    add %r15, %rax      # rax = j*n + k (index of A[j][k])
    movsd (%r13,%rax,8), %xmm5  # xmm5 = A[j][k]
    
    mulsd %xmm5, %xmm4  # xmm4 = A[i][k] * A[j][k]
    addsd %xmm4, %xmm1  # xmm1 += A[i][k] * A[j][k]
    
    inc %r15
    jmp .sum_row_loop
    
.sum_row_done:
    subsd %xmm1, %xmm0  # xmm0 = A[i][j] - sum
    divsd %xmm3, %xmm0  # xmm0 /= A[j][j]
    
    # Store A[i][j]
    mov %rbx, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm0, (%r13,%rax,8)
    
    inc %rbx
    jmp .row_loop
    
.row_loop_done:
    inc %r14
    jmp .column_loop
    
.success:
    xor %rax, %rax      # return 0
    jmp .return
    
.failure:
    mov %r14, %rax
    inc %rax            # return j+1
    
.return:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
