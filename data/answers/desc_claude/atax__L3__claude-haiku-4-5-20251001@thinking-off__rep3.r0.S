.globl atax
.type atax, @function

atax:
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A (pointer to m x n matrix, row-major)
    # rcx = x (pointer to n-element vector)
    # r8 = y (pointer to m-element vector, output)
    # r9 = tmp (pointer to m-element vector, scratch)
    
    # Step 1: Compute tmp = A * x (m-element result)
    # Step 2: Compute y = A^T * tmp (n-element result)
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    mov r12, rdi        # r12 = m
    mov r13, rsi        # r13 = n
    mov r14, rdx        # r14 = A
    mov r15, rcx        # r15 = x
    
    # r8 already contains y
    # r9 already contains tmp
    
    # Step 1: tmp = A * x
    # For each row i from 0 to m-1:
    #   tmp[i] = sum over j of A[i*n + j] * x[j]
    
    xor rbx, rbx        # rbx = i (row counter)
    
.L_row_loop_step1:
    cmp rbx, r12        # if i >= m, done with step 1
    jge .L_step1_done
    
    # Compute tmp[i] = dot product of row i with x
    movsd xmm0, [rel .L_zero_const]  # xmm0 = 0.0 (accumulator)
    xor r10, r10        # r10 = j (column counter)
    
.L_col_loop_step1:
    cmp r10, r13        # if j >= n, done with this row
    jge .L_col_loop_step1_done
    
    # A[i*n + j] is at r14 + (i*n + j)*8
    mov rax, rbx
    imul rax, r13
    add rax, r10
    shl rax, 3          # multiply by 8 (sizeof double)
    
    movsd xmm1, [r14 + rax]  # xmm1 = A[i*n + j]
    movsd xmm2, [r15 + r10*8]  # xmm2 = x[j]
    
    mulsd xmm1, xmm2        # xmm1 = A[i*n + j] * x[j]
    addsd xmm0, xmm1        # xmm0 += product
    
    inc r10
    jmp .L_col_loop_step1
    
.L_col_loop_step1_done:
    # Store tmp[i]
    movsd [r9 + rbx*8], xmm0
    
    inc rbx
    jmp .L_row_loop_step1
    
.L_step1_done:
    # Step 2: y = A^T * tmp
    # For each column j from 0 to n-1:
    #   y[j] = sum over i of A[i*n + j] * tmp[i]
    
    xor rbx, rbx        # rbx = j (column counter)
    
.L_col_loop_step2:
    cmp rbx, r13        # if j >= n, done
    jge .L_step2_done
    
    # Compute y[j] = dot product of column j with tmp
    movsd xmm0, [rel .L_zero_const]  # xmm0 = 0.0 (accumulator)
    xor r10, r10        # r10 = i (row counter)
    
.L_row_loop_step2:
    cmp r10, r12        # if i >= m, done with this column
    jge .L_row_loop_step2_done
    
    # A[i*n + j] is at r14 + (i*n + j)*8
    mov rax, r10
    imul rax, r13
    add rax, rbx
    shl rax, 3          # multiply by 8 (sizeof double)
    
    movsd xmm1, [r14 + rax]  # xmm1 = A[i*n + j]
    movsd xmm2, [r9 + r10*8]  # xmm2 = tmp[i]
    
    mulsd xmm1, xmm2        # xmm1 = A[i*n + j] * tmp[i]
    addsd xmm0, xmm1        # xmm0 += product
    
    inc r10
    jmp .L_row_loop_step2
    
.L_row_loop_step2_done:
    # Store y[j]
    movsd [r8 + rbx*8], xmm0
    
    inc rbx
    jmp .L_col_loop_step2
    
.L_step2_done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .rodata
.L_zero_const:
    .double 0.0
