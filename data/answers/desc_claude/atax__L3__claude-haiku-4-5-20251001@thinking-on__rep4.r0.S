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
    
    xor rax, rax        # i = 0 (row counter)
    
.loop_i_tmp:
    cmp rax, rdi        # if i >= m, done with step 1
    jge .step2
    
    xorpd xmm0, xmm0   # sum = 0.0 (accumulator for tmp[i])
    xor r10, r10        # j = 0 (column counter)
    
.loop_j_tmp:
    cmp r10, rsi        # if j >= n, done with this row
    jge .done_j_tmp
    
    # Calculate index: i*n + j
    mov r11, rax
    imul r11, rsi       # r11 = i*n
    add r11, r10        # r11 = i*n + j
    
    # tmp[i] += A[i*n + j] * x[j]
    movsd xmm1, [rdx + r11*8]   # xmm1 = A[i*n + j]
    movsd xmm2, [rcx + r10*8]   # xmm2 = x[j]
    mulsd xmm1, xmm2           # xmm1 = A[i*n + j] * x[j]
    addsd xmm0, xmm1           # accumulate
    
    inc r10
    jmp .loop_j_tmp
    
.done_j_tmp:
    movsd [r9 + rax*8], xmm0   # tmp[i] = accumulated sum
    inc rax
    jmp .loop_i_tmp
    
.step2:
    # Step 2: Compute y = A^T * tmp
    # For each column j: y[j] = sum of A[i*n + j] * tmp[i] for i = 0..m-1
    
    xor rax, rax        # j = 0 (column counter)
    
.loop_j_y:
    cmp rax, rsi        # if j >= n, done
    jge .done
    
    xorpd xmm0, xmm0   # sum = 0.0 (accumulator for y[j])
    xor r10, r10        # i = 0 (row counter)
    
.loop_i_y:
    cmp r10, rdi        # if i >= m, done with this column
    jge .done_i_y
    
    # Calculate index: i*n + j
    mov r11, r10
    imul r11, rsi       # r11 = i*n
    add r11, rax        # r11 = i*n + j
    
    # y[j] += A[i*n + j] * tmp[i]
    movsd xmm1, [rdx + r11*8]   # xmm1 = A[i*n + j]
    movsd xmm2, [r9 + r10*8]    # xmm2 = tmp[i]
    mulsd xmm1, xmm2           # xmm1 = A[i*n + j] * tmp[i]
    addsd xmm0, xmm1           # accumulate
    
    inc r10
    jmp .loop_i_y
    
.done_i_y:
    movsd [r8 + rax*8], xmm0   # y[j] = accumulated sum
    inc rax
    jmp .loop_j_y
    
.done:
    ret
