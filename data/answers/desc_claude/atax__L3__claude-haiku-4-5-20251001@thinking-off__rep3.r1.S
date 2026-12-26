.globl atax
.type atax, @function

atax:
    # Arguments (System V x86-64 calling convention):
    # rdi = m
    # rsi = n
    # rdx = A (pointer to m x n matrix, row-major)
    # rcx = x (pointer to n-element vector)
    # r8 = y (pointer to m-element vector, output)
    # r9 = tmp (pointer to m-element vector, scratch)
    
    push %rbp
    movq %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    movq %rdi, %r12        # r12 = m
    movq %rsi, %r13        # r13 = n
    movq %rdx, %r14        # r14 = A
    movq %rcx, %r15        # r15 = x
    
    # r8 already contains y
    # r9 already contains tmp
    
    # Step 1: tmp = A * x
    # For each row i from 0 to m-1:
    #   tmp[i] = sum over j of A[i*n + j] * x[j]
    
    xorq %rbx, %rbx        # rbx = i (row counter)
    
.L_row_loop_step1:
    cmpq %r12, %rbx        # if i >= m, done with step 1
    jge .L_step1_done
    
    # Compute tmp[i] = dot product of row i with x
    xorpd %xmm0, %xmm0    # xmm0 = 0.0 (accumulator)
    xorq %r10, %r10        # r10 = j (column counter)
    
.L_col_loop_step1:
    cmpq %r13, %r10        # if j >= n, done with this row
    jge .L_col_loop_step1_done
    
    # A[i*n + j] is at r14 + (i*n + j)*8
    movq %rbx, %rax
    imulq %r13, %rax
    addq %r10, %rax
    shlq $3, %rax          # multiply by 8 (sizeof double)
    
    movsd (%r14, %rax), %xmm1  # xmm1 = A[i*n + j]
    movsd (%r15, %r10, 8), %xmm2  # xmm2 = x[j]
    
    mulsd %xmm2, %xmm1        # xmm1 = A[i*n + j] * x[j]
    addsd %xmm1, %xmm0        # xmm0 += product
    
    incq %r10
    jmp .L_col_loop_step1
    
.L_col_loop_step1_done:
    # Store tmp[i]
    movsd %xmm0, (%r9, %rbx, 8)
    
    incq %rbx
    jmp .L_row_loop_step1
    
.L_step1_done:
    # Step 2: y = A^T * tmp
    # For each column j from 0 to n-1:
    #   y[j] = sum over i of A[i*n + j] * tmp[i]
    
    xorq %rbx, %rbx        # rbx = j (column counter)
    
.L_col_loop_step2:
    cmpq %r13, %rbx        # if j >= n, done
    jge .L_step2_done
    
    # Compute y[j] = dot product of column j with tmp
    xorpd %xmm0, %xmm0    # xmm0 = 0.0 (accumulator)
    xorq %r10, %r10        # r10 = i (row counter)
    
.L_row_loop_step2:
    cmpq %r12, %r10        # if i >= m, done with this column
    jge .L_row_loop_step2_done
    
    # A[i*n + j] is at r14 + (i*n + j)*8
    movq %r10, %rax
    imulq %r13, %rax
    addq %rbx, %rax
    shlq $3, %rax          # multiply by 8 (sizeof double)
    
    movsd (%r14, %rax), %xmm1  # xmm1 = A[i*n + j]
    movsd (%r9, %r10, 8), %xmm2  # xmm2 = tmp[i]
    
    mulsd %xmm2, %xmm1        # xmm1 = A[i*n + j] * tmp[i]
    addsd %xmm1, %xmm0        # xmm0 += product
    
    incq %r10
    jmp .L_row_loop_step2
    
.L_row_loop_step2_done:
    # Store y[j]
    movsd %xmm0, (%r8, %rbx, 8)
    
    incq %rbx
    jmp .L_col_loop_step2
    
.L_step2_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
