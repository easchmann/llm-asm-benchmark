.globl cholesky

cholesky:
    # Arguments:
    # rdi = n (matrix size)
    # rsi = A (pointer to n x n matrix in row-major order)
    
    # Return value:
    # rax = 0 if successful, k+1 if not positive definite at step k
    
    # Save callee-saved registers
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    # rdi = n
    # rsi = A
    # r12 = n (save it)
    mov %rdi, %r12
    
    # Check if n < 1
    cmp $0, %r12
    jle .Lreturn_zero
    
    # Main Cholesky loop: k = 0 to n-1
    xor %r13, %r13        # k = 0
    
.Louter_loop:
    cmp %r12, %r13
    jge .Lreturn_zero     # k >= n, done
    
    # Compute A[k,k] -= sum of A[k,j]^2 for j = 0..k-1
    mov %r13, %rax
    imul %r12, %rax       # rax = k*n
    add %r13, %rax        # rax = k*n + k = k*(n+1)
    shl $3, %rax          # rax = k*(n+1)*8 (byte offset to A[k,k])
    
    movsd (%rsi,%rax), %xmm0  # xmm0 = A[k,k]
    
    # Subtract sum of squares
    xor %r14, %r14        # j = 0
    pxor %xmm1, %xmm1     # xmm1 = sum accumulator
    
.Linner_sum_loop:
    cmp %r13, %r14
    jge .Linner_sum_done
    
    # Get A[k,j]
    mov %r13, %rax
    imul %r12, %rax
    add %r14, %rax
    shl $3, %rax
    movsd (%rsi,%rax), %xmm2  # xmm2 = A[k,j]
    
    # xmm1 += xmm2 * xmm2
    movapd %xmm2, %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    
    inc %r14
    jmp .Linner_sum_loop
    
.Linner_sum_done:
    subsd %xmm1, %xmm0    # xmm0 = A[k,k] - sum
    
    # Check if A[k,k] > 0
    pxor %xmm2, %xmm2
    ucomisd %xmm0, %xmm2  # Compare 0.0 with A[k,k]
    jae .Lnot_positive_definite  # Jump if 0.0 >= A[k,k] (A[k,k] <= 0)
    
    # A[k,k] = sqrt(A[k,k])
    sqrtsd %xmm0, %xmm0
    
    # Store back A[k,k]
    mov %r13, %rax
    imul %r12, %rax
    add %r13, %rax
    shl $3, %rax
    movsd %xmm0, (%rsi,%rax)
    
    # Now update the elements below: A[i,k] for i = k+1..n-1
    mov %r13, %r14
    inc %r14              # i = k+1
    
.Lupdate_loop:
    cmp %r12, %r14
    jge .Louter_loop_next
    
    # Compute A[i,k] -= sum of A[i,j] * A[k,j] for j = 0..k-1
    mov %r14, %rax
    imul %r12, %rax
    add %r13, %rax
    shl $3, %rax
    
    movsd (%rsi,%rax), %xmm0  # xmm0 = A[i,k]
    
    xor %r15, %r15        # j = 0
    pxor %xmm1, %xmm1     # xmm1 = sum accumulator
    
.Lupdate_sum_loop:
    cmp %r13, %r15
    jge .Lupdate_sum_done
    
    # Get A[i,j]
    mov %r14, %rax
    imul %r12, %rax
    add %r15, %rax
    shl $3, %rax
    movsd (%rsi,%rax), %xmm2  # xmm2 = A[i,j]
    
    # Get A[k,j]
    mov %r13, %rax
    imul %r12, %rax
    add %r15, %rax
    shl $3, %rax
    movsd (%rsi,%rax), %xmm3  # xmm3 = A[k,j]
    
    # xmm1 += xmm2 * xmm3
    movapd %xmm2, %xmm4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm1
    
    inc %r15
    jmp .Lupdate_sum_loop
    
.Lupdate_sum_done:
    subsd %xmm1, %xmm0    # xmm0 = A[i,k] - sum
    
    # A[i,k] /= A[k,k]
    mov %r13, %rax
    imul %r12, %rax
    add %r13, %rax
    shl $3, %rax
    movsd (%rsi,%rax), %xmm2  # xmm2 = A[k,k]
    
    divsd %xmm2, %xmm0
    
    # Store back A[i,k]
    mov %r14, %rax
    imul %r12, %rax
    add %r13, %rax
    shl $3, %rax
    movsd %xmm0, (%rsi,%rax)
    
    inc %r14
    jmp .Lupdate_loop
    
.Louter_loop_next:
    inc %r13
    jmp .Louter_loop
    
.Lreturn_zero:
    xor %rax, %rax
    jmp .Lreturn
    
.Lnot_positive_definite:
    mov %r13, %rax
    inc %rax               # return k+1
    jmp .Lreturn
    
.Lreturn:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
