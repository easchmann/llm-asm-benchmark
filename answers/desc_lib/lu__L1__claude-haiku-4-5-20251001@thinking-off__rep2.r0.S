.globl lu
.type lu, @function
lu:
    # rdi = n
    # rsi = A (pointer to double array)
    # rdx = ipiv (pointer to long array)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Local variables (use stack):
    # rsp-8: info (initialized to 0)
    # rsp-16: k (loop counter)
    # rsp-24: p (pivot row index)
    # rsp-32: max_val (maximum absolute value)
    # rsp-40: i (inner loop counter)
    # rsp-48: j (inner loop counter)
    # rsp-56: temp_val
    
    sub $64, %rsp
    
    mov $0, %rax
    mov %rax, -8(%rbp)      # info = 0
    
    xor %r12, %r12          # k = 0
    mov %rdi, %r13          # r13 = n
    mov %rsi, %r14          # r14 = A
    mov %rdx, %r15          # r15 = ipiv
    
.loop_k:
    cmp %r13, %r12          # if k >= n
    jge .done
    
    # Find pivot: smallest row i >= k with largest |A[i][k]|
    mov %r12, %rbx          # p = k (pivot row index)
    movsd .LC0(%rip), %xmm0 # max_val = 0.0
    
    mov %r12, %rax          # i = k
.find_pivot_loop:
    cmp %r13, %rax          # if i >= n
    jge .find_pivot_done
    
    # Calculate offset: A[i*n + k]
    mov %rax, %rcx
    imul %r13, %rcx         # rcx = i*n
    add %r12, %rcx          # rcx = i*n + k
    movsd (%r14, %rcx, 8), %xmm1  # xmm1 = A[i][k]
    
    # Take absolute value
    movsd %xmm1, %xmm2
    xorpd %xmm3, %xmm3
    cmpsd $2, %xmm3, %xmm2  # xmm2 = (A[i][k] < 0) ? all 1s : 0
    movsd .LC1(%rip), %xmm3 # xmm3 = -1.0
    andpd %xmm2, %xmm3      # xmm3 = (negative) ? -1.0 : 0
    addsd .LC2(%rip), %xmm3 # xmm3 = (negative) ? -1.0 : 1.0
    mulsd %xmm3, %xmm1      # xmm1 = |A[i][k]|
    
    # Compare with max_val
    comisd %xmm0, %xmm1
    jbe .skip_update_pivot
    
    movsd %xmm1, %xmm0      # max_val = |A[i][k]|
    mov %rax, %rbx          # p = i
    
.skip_update_pivot:
    inc %rax
    jmp .find_pivot_loop
    
.find_pivot_done:
    # ipiv[k] = p
    mov %rbx, (%r15, %r12, 8)
    
    # Calculate A[p][k]
    mov %rbx, %rcx
    imul %r13, %rcx
    add %r12, %rcx
    movsd (%r14, %rcx, 8), %xmm1
    
    # Check if A[p][k] != 0
    xorpd %xmm2, %xmm2
    comisd %xmm2, %xmm1
    je .zero_pivot
    
    # Swap rows k and p
    cmp %rbx, %r12
    je .skip_swap
    
    xor %rax, %rax          # j = 0
.swap_loop:
    cmp %r13, %rax
    jge .skip_swap
    
    # Calculate A[k][j] and A[p][j] offsets
    mov %r12, %rcx
    imul %r13, %rcx
    add %rax, %rcx          # rcx = k*n + j
    
    mov %rbx, %r8
    imul %r13, %r8
    add %rax, %r8           # r8 = p*n + j
    
    movsd (%r14, %rcx, 8), %xmm0  # xmm0 = A[k][j]
    movsd (%r14, %r8, 8), %xmm1   # xmm1 = A[p][j]
    movsd %xmm1, (%r14, %rcx, 8)  # A[k][j] = A[p][j]
    movsd %xmm0, (%r14, %r8, 8)   # A[p][j] = A[k][j]
    
    inc %rax
    jmp .swap_loop
    
.skip_swap:
    # Divide A[i][k] by A[k][k] for i > k
    mov %r12, %rcx
    imul %r13, %rcx
    add %r12, %rcx
    movsd (%r14, %rcx, 8), %xmm0  # xmm0 = A[k][k]
    
    mov %r12, %rax
    inc %rax                # i = k+1
.divide_loop:
    cmp %r13, %rax
    jge .divide_done
    
    mov %rax, %rcx
    imul %r13, %rcx
    add %r12, %rcx         # rcx = i*n + k
    movsd (%r14, %rcx, 8), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r14, %rcx, 8)
    
    inc %rax
    jmp .divide_loop
    
.divide_done:
    jmp .update_matrix
    
.zero_pivot:
    # Check if info == 0
    cmp $0, -8(%rbp)
    jne .update_matrix
    
    # info = k + 1
    mov %r12, %rax
    inc %rax
    mov %rax, -8(%rbp)
    
.update_matrix:
    # Update A[i][j] for i > k, j > k
    mov %r12, %rax
    inc %rax                # i = k+1
.update_i_loop:
    cmp %r13, %rax
    jge .next_k
    
    mov %r12, %r8
    inc %r8                 # j = k+1
.update_j_loop:
    cmp %r13, %r8
    jge .next_i
    
    # Calculate offsets
    # A[i][j]
    mov %rax, %rcx
    imul %r13, %rcx
    add %r8, %rcx
    
    # A[i][k]
    mov %rax, %r9
    imul %r13, %r9
    add %r12, %r9
    
    # A[k][j]
    mov %r12, %r10
    imul %r13, %r10
    add %r8, %r10
    
    movsd (%r14, %rcx, 8), %xmm0  # xmm0 = A[i][j]
    movsd (%r14, %r9, 8), %xmm1   # xmm1 = A[i][k]
    movsd (%r14, %r10, 8), %xmm2  # xmm2 = A[k][j]
    
    mulsd %xmm2, %xmm1            # xmm1 = A[i][k] * A[k][j]
    subsd %xmm1, %xmm0            # xmm0 = A[i][j] - A[i][k]*A[k][j]
    movsd %xmm0, (%r14, %rcx, 8)  # A[i][j] = result
    
    inc %r8
    jmp .update_j_loop
    
.next_i:
    inc %rax
    jmp .update_i_loop
    
.next_k:
    inc %r12
    jmp .loop_k
    
.done:
    mov -8(%rbp), %rax      # return info
    
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.LC0:
    .double 0.0
.LC1:
    .double -1.0
.LC2:
    .double 1.0
