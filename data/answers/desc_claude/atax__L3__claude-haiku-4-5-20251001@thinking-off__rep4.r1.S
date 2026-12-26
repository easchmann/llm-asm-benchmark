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
    
    pushq rbp
    movq rbp, rsp
    pushq rbx
    pushq r12
    pushq r13
    pushq r14
    pushq r15
    
    movq r12, rdi        # r12 = m
    movq r13, rsi        # r13 = n
    movq r14, rdx        # r14 = A
    movq r15, rcx        # r15 = x
    # r8 = y (already in r8)
    # r9 = tmp (already in r9)
    
    # Step 1: Compute tmp = A * x
    xorq rbx, rbx        # rbx = i (row counter)
    
.loop1_rows:
    cmpq rbx, r12        # if i >= m, done with step 1
    jge .step2_start
    
    # Compute tmp[i] = sum(A[i*n + j] * x[j] for j in 0..n-1)
    xorpd %xmm0, %xmm0   # xmm0 = accumulator (0.0)
    xorq rcx, rcx        # rcx = j (column counter)
    
.loop1_cols:
    cmpq rcx, r13        # if j >= n, done with this row
    jge .loop1_cols_done
    
    # Load A[i*n + j]
    movq rax, rbx
    imulq r13, rax       # rax = i*n
    addq rcx, rax        # rax = i*n + j
    movsd (r14, rax, 8), %xmm1  # xmm1 = A[i*n + j]
    
    # Load x[j]
    movsd (r15, rcx, 8), %xmm2   # xmm2 = x[j]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1    # xmm1 = A[i*n + j] * x[j]
    addsd %xmm1, %xmm0    # xmm0 += xmm1
    
    incq rcx
    jmp .loop1_cols
    
.loop1_cols_done:
    # Store tmp[i]
    movsd %xmm0, (r9, rbx, 8)
    
    incq rbx
    jmp .loop1_rows
    
.step2_start:
    # Step 2: Compute y = A^T * tmp
    # y[j] = sum(A[i*n + j] * tmp[i] for i in 0..m-1)
    
    xorq rcx, rcx        # rcx = j (column counter)
    
.loop2_cols:
    cmpq rcx, r13        # if j >= n, done
    jge .done
    
    # Compute y[j] = sum(A[i*n + j] * tmp[i] for i in 0..m-1)
    xorpd %xmm0, %xmm0   # xmm0 = accumulator (0.0)
    xorq rbx, rbx        # rbx = i (row counter)
    
.loop2_rows:
    cmpq rbx, r12        # if i >= m, done with this column
    jge .loop2_rows_done
    
    # Load A[i*n + j]
    movq rax, rbx
    imulq r13, rax       # rax = i*n
    addq rcx, rax        # rax = i*n + j
    movsd (r14, rax, 8), %xmm1   # xmm1 = A[i*n + j]
    
    # Load tmp[i]
    movsd (r9, rbx, 8), %xmm2     # xmm2 = tmp[i]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1    # xmm1 = A[i*n + j] * tmp[i]
    addsd %xmm1, %xmm0    # xmm0 += xmm1
    
    incq rbx
    jmp .loop2_rows
    
.loop2_rows_done:
    # Store y[j]
    movsd %xmm0, (r8, rcx, 8)
    
    incq rcx
    jmp .loop2_cols
    
.done:
    popq r15
    popq r14
    popq r13
    popq r12
    popq rbx
    popq rbp
    ret
