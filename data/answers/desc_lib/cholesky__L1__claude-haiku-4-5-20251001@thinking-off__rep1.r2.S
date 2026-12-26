.globl cholesky

cholesky:
    # Arguments:
    # rdi = n (long)
    # rsi = A (double* pointer)
    
    # Return value: 0 on success, j+1 on failure (when d <= 0)
    
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # n in rdi, A in rsi
    cmpq $1, %rdi
    jl .return_success
    
    xorq %r8, %r8              # j = 0
    
.column_loop:
    cmpq %rdi, %r8             # if j >= n, return success
    jge .return_success
    
    # Calculate d = A[j][j] - sum over k from 0 to j-1 of A[j][k]^2
    movq %r8, %rax
    imulq %rdi, %rax           # rax = j * n
    addq %r8, %rax             # rax = j * n + j
    movsd (%rsi,%rax,8), %xmm0  # xmm0 = A[j][j]
    
    # Sum of squares from k=0 to j-1
    xorpd %xmm1, %xmm1       # xmm1 = 0.0 (sum accumulator)
    xorq %r10, %r10            # k = 0
    
.sum_squares_loop:
    cmpq %r8, %r10             # if k >= j, break
    jge .sum_squares_done
    
    movq %r8, %rax
    imulq %rdi, %rax           # rax = j * n
    addq %r10, %rax            # rax = j * n + k
    movsd (%rsi,%rax,8), %xmm2  # xmm2 = A[j][k]
    mulsd %xmm2, %xmm2        # xmm2 = A[j][k]^2
    addsd %xmm2, %xmm1        # xmm1 += A[j][k]^2
    
    incq %r10
    jmp .sum_squares_loop
    
.sum_squares_done:
    subsd %xmm1, %xmm0        # xmm0 = d = A[j][j] - sum
    
    # Check if d > 0
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm0       # compare d with 0.0
    jbe .not_positive          # if d <= 0, fail
    
    # A[j][j] = sqrt(d)
    sqrtsd %xmm0, %xmm0
    movq %r8, %rax
    imulq %rdi, %rax
    addq %r8, %rax
    movsd %xmm0, (%rsi,%rax,8)
    
    # For each row i from j+1 to n-1
    movq %r8, %r9
    incq %r9                  # r9 = i = j + 1
    
.row_loop:
    cmpq %rdi, %r9             # if i >= n, done with column
    jge .next_column
    
    # Calculate A[i][j] = (A[i][j] - sum over k from 0 to j-1 of A[i][k] * A[j][k]) / A[j][j]
    movq %r9, %rax
    imulq %rdi, %rax
    addq %r8, %rax             # rax = i * n + j
    movsd (%rsi,%rax,8), %xmm3  # xmm3 = A[i][j]
    
    # Sum of products from k=0 to j-1
    xorpd %xmm1, %xmm1       # xmm1 = 0.0 (sum accumulator)
    xorq %r10, %r10            # k = 0
    
.sum_products_loop:
    cmpq %r8, %r10             # if k >= j, break
    jge .sum_products_done
    
    movq %r9, %rax
    imulq %rdi, %rax
    addq %r10, %rax            # rax = i * n + k
    movsd (%rsi,%rax,8), %xmm2  # xmm2 = A[i][k]
    
    movq %r8, %rax
    imulq %rdi, %rax
    addq %r10, %rax            # rax = j * n + k
    movsd (%rsi,%rax,8), %xmm4  # xmm4 = A[j][k]
    
    mulsd %xmm4, %xmm2        # xmm2 = A[i][k] * A[j][k]
    addsd %xmm2, %xmm1        # xmm1 += product
    
    incq %r10
    jmp .sum_products_loop
    
.sum_products_done:
    subsd %xmm1, %xmm3        # xmm3 = A[i][j] - sum
    
    # Get A[j][j] for division
    movq %r8, %rax
    imulq %rdi, %rax
    addq %r8, %rax             # rax = j * n + j
    movsd (%rsi,%rax,8), %xmm4  # xmm4 = A[j][j]
    
    divsd %xmm4, %xmm3        # xmm3 = result / A[j][j]
    
    # Store A[i][j]
    movq %r9, %rax
    imulq %rdi, %rax
    addq %r8, %rax             # rax = i * n + j
    movsd %xmm3, (%rsi,%rax,8)
    
    incq %r9
    jmp .row_loop
    
.next_column:
    incq %r8
    jmp .column_loop
    
.not_positive:
    movq %r8, %rax
    incq %rax                  # return j + 1
    jmp .done
    
.return_success:
    xorq %rax, %rax            # return 0
    
.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
