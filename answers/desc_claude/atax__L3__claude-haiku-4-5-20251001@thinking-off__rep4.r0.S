.globl atax
.section .text
atax:
    # Arguments:
    # rdi = m (number of rows)
    # rsi = n (number of columns)
    # rdx = A (m x n matrix, row-major)
    # rcx = x (n elements)
    # r8 = y (n elements, output)
    # r9 = tmp (m elements, scratch)
    
    # Step 1: Compute tmp = A * x (m-element vector)
    # tmp[i] = sum(A[i*n + j] * x[j] for j in 0..n-1)
    
    # Step 2: Compute y = A^T * tmp (n-element vector)
    # y[j] = sum(A[i*n + j] * tmp[i] for i in 0..m-1)
    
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
    # r8 = y (already in r8)
    # r9 = tmp (already in r9)
    
    # Step 1: Compute tmp = A * x
    xor rbx, rbx        # rbx = i (row counter)
    
.loop1_rows:
    cmp rbx, r12        # if i >= m, done with step 1
    jge .step2_start
    
    # Compute tmp[i] = sum(A[i*n + j] * x[j] for j in 0..n-1)
    xorpd xmm0, xmm0   # xmm0 = accumulator (0.0)
    xor rcx, rcx        # rcx = j (column counter)
    
.loop1_cols:
    cmp rcx, r13        # if j >= n, done with this row
    jge .loop1_cols_done
    
    # Load A[i*n + j]
    mov rax, rbx
    imul rax, r13       # rax = i*n
    add rax, rcx        # rax = i*n + j
    movsd xmm1, [r14 + rax*8]  # xmm1 = A[i*n + j]
    
    # Load x[j]
    movsd xmm2, [r15 + rcx*8]   # xmm2 = x[j]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2    # xmm1 = A[i*n + j] * x[j]
    addsd xmm0, xmm1    # xmm0 += xmm1
    
    inc rcx
    jmp .loop1_cols
    
.loop1_cols_done:
    # Store tmp[i]
    movsd [r9 + rbx*8], xmm0
    
    inc rbx
    jmp .loop1_rows
    
.step2_start:
    # Step 2: Compute y = A^T * tmp
    # y[j] = sum(A[i*n + j] * tmp[i] for i in 0..m-1)
    
    xor rcx, rcx        # rcx = j (column counter)
    
.loop2_cols:
    cmp rcx, r13        # if j >= n, done
    jge .done
    
    # Compute y[j] = sum(A[i*n + j] * tmp[i] for i in 0..m-1)
    xorpd xmm0, xmm0   # xmm0 = accumulator (0.0)
    xor rbx, rbx        # rbx = i (row counter)
    
.loop2_rows:
    cmp rbx, r12        # if i >= m, done with this column
    jge .loop2_rows_done
    
    # Load A[i*n + j]
    mov rax, rbx
    imul rax, r13       # rax = i*n
    add rax, rcx        # rax = i*n + j
    movsd xmm1, [r14 + rax*8]   # xmm1 = A[i*n + j]
    
    # Load tmp[i]
    movsd xmm2, [r9 + rbx*8]     # xmm2 = tmp[i]
    
    # Multiply and accumulate
    mulsd xmm1, xmm2    # xmm1 = A[i*n + j] * tmp[i]
    addsd xmm0, xmm1    # xmm0 += xmm1
    
    inc rbx
    jmp .loop2_rows
    
.loop2_rows_done:
    # Store y[j]
    movsd [r8 + rcx*8], xmm0
    
    inc rcx
    jmp .loop2_cols
    
.done:
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
