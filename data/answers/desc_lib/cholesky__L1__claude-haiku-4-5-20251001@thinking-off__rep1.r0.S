.globl cholesky

cholesky:
    # Arguments:
    # rdi = n (long)
    # rsi = A (double* pointer)
    
    # Return value: 0 on success, j+1 on failure (when d <= 0)
    
    # Registers:
    # rdi = n
    # rsi = A
    # r8 = current column j
    # r9 = current row i
    # r10 = loop counter for k
    # xmm0, xmm1, xmm2, xmm3 = temporary doubles
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # n in rdi, A in rsi
    cmp rdi, 1
    jl .return_success
    
    xor r8, r8              # j = 0
    
.column_loop:
    cmp r8, rdi             # if j >= n, return success
    jge .return_success
    
    # Calculate d = A[j][j] - sum over k from 0 to j-1 of A[j][k]^2
    mov rax, r8
    imul rax, rdi           # rax = j * n
    add rax, r8             # rax = j * n + j
    movsd xmm0, [rsi + rax*8]  # xmm0 = A[j][j]
    
    # Sum of squares from k=0 to j-1
    xorpd xmm1, xmm1       # xmm1 = 0.0 (sum accumulator)
    xor r10, r10            # k = 0
    
.sum_squares_loop:
    cmp r10, r8             # if k >= j, break
    jge .sum_squares_done
    
    mov rax, r8
    imul rax, rdi           # rax = j * n
    add rax, r10            # rax = j * n + k
    movsd xmm2, [rsi + rax*8]  # xmm2 = A[j][k]
    mulsd xmm2, xmm2        # xmm2 = A[j][k]^2
    addsd xmm1, xmm2        # xmm1 += A[j][k]^2
    
    inc r10
    jmp .sum_squares_loop
    
.sum_squares_done:
    subsd xmm0, xmm1        # xmm0 = d = A[j][j] - sum
    
    # Check if d > 0
    xorpd xmm2, xmm2
    comisd xmm0, xmm2       # compare d with 0.0
    jbe .not_positive       # if d <= 0, fail
    
    # A[j][j] = sqrt(d)
    sqrtsd xmm0, xmm0
    mov rax, r8
    imul rax, rdi
    add rax, r8
    movsd [rsi + rax*8], xmm0
    
    # For each row i from j+1 to n-1
    mov r9, r8
    inc r9                  # r9 = i = j + 1
    
.row_loop:
    cmp r9, rdi             # if i >= n, done with column
    jge .next_column
    
    # Calculate A[i][j] = (A[i][j] - sum over k from 0 to j-1 of A[i][k] * A[j][k]) / A[j][j]
    mov rax, r9
    imul rax, rdi
    add rax, r8             # rax = i * n + j
    movsd xmm3, [rsi + rax*8]  # xmm3 = A[i][j]
    
    # Sum of products from k=0 to j-1
    xorpd xmm1, xmm1       # xmm1 = 0.0 (sum accumulator)
    xor r10, r10            # k = 0
    
.sum_products_loop:
    cmp r10, r8             # if k >= j, break
    jge .sum_products_done
    
    mov rax, r9
    imul rax, rdi
    add rax, r10            # rax = i * n + k
    movsd xmm2, [rsi + rax*8]  # xmm2 = A[i][k]
    
    mov rax, r8
    imul rax, rdi
    add rax, r10            # rax = j * n + k
    movsd xmm4, [rsi + rax*8]  # xmm4 = A[j][k]
    
    mulsd xmm2, xmm4        # xmm2 = A[i][k] * A[j][k]
    addsd xmm1, xmm2        # xmm1 += product
    
    inc r10
    jmp .sum_products_loop
    
.sum_products_done:
    subsd xmm3, xmm1        # xmm3 = A[i][j] - sum
    
    # Get A[j][j] for division
    mov rax, r8
    imul rax, rdi
    add rax, r8             # rax = j * n + j
    movsd xmm4, [rsi + rax*8]  # xmm4 = A[j][j]
    
    divsd xmm3, xmm4        # xmm3 = result / A[j][j]
    
    # Store A[i][j]
    mov rax, r9
    imul rax, rdi
    add rax, r8             # rax = i * n + j
    movsd [rsi + rax*8], xmm3
    
    inc r9
    jmp .row_loop
    
.next_column:
    inc r8
    jmp .column_loop
    
.not_positive:
    mov rax, r8
    inc rax                 # return j + 1
    jmp .done
    
.return_success:
    xor rax, rax            # return 0
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
