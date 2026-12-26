.globl lu

lu:
    # rdi = n
    # rsi = A (pointer to array)
    # rdx = ipiv (pointer to array)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Register allocation:
    # rdi = n
    # rsi = A
    # rdx = ipiv
    # r8 = k (loop counter)
    # r9 = p (pivot index)
    # r10 = i (inner loop counter)
    # r11 = j (innermost loop counter)
    # r12 = info
    # r13 = temp for calculations
    # r14 = stride (n)
    # r15 = n (copy)
    
    xor %r12, %r12          # info = 0
    mov %rdi, %r14          # r14 = n (stride)
    mov %rdi, %r15          # r15 = n
    xor %r8, %r8            # k = 0
    
.L_k_loop:
    cmp %r8, %r15           # k < n?
    jle .L_k_loop_end
    
    # Find pivot: p = k
    mov %r8, %r9            # p = k
    mov %r8, %r10           # i = k + 1
    inc %r10
    
.L_pivot_loop:
    cmp %r10, %r15          # i < n?
    jle .L_pivot_loop_end
    
    # Compare fabs(A[i*n+k]) with fabs(A[p*n+k])
    # Calculate i*n + k
    mov %r10, %r13
    imul %r14, %r13         # r13 = i*n
    add %r8, %r13           # r13 = i*n + k
    
    # Calculate p*n + k
    mov %r9, %rax
    imul %r14, %rax         # rax = p*n
    add %r8, %rax           # rax = p*n + k
    
    # Load values
    movsd (%rsi,%r13,8), %xmm0   # xmm0 = A[i*n+k]
    movsd (%rsi,%rax,8), %xmm1   # xmm1 = A[p*n+k]
    
    # Take absolute values using bit manipulation
    # Create mask: 0x7fffffffffffffff (sign bit clear)
    pcmpeqd %xmm3, %xmm3        # xmm3 = all 1s
    psrld $1, %xmm3             # xmm3 = 0x7fffffff in each 32-bit word
    pshufd $0x44, %xmm3, %xmm3  # replicate to 64-bit
    
    andpd %xmm3, %xmm0         # fabs(A[i*n+k])
    andpd %xmm3, %xmm1         # fabs(A[p*n+k])
    
    # Compare
    comisd %xmm1, %xmm0
    jbe .L_pivot_loop_cont
    mov %r10, %r9           # p = i
    
.L_pivot_loop_cont:
    inc %r10
    jmp .L_pivot_loop
    
.L_pivot_loop_end:
    # ipiv[k] = p
    mov %r9, (%rdx,%r8,8)
    
    # Calculate A[p*n+k]
    mov %r9, %r13
    imul %r14, %r13
    add %r8, %r13
    movsd (%rsi,%r13,8), %xmm0  # xmm0 = A[p*n+k]
    
    # if (A[p*n+k] != 0.0)
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp .L_zero_pivot          # NaN check
    je .L_zero_pivot
    
    # A[p*n+k] != 0.0: swap rows if p != k
    cmp %r9, %r8
    je .L_no_swap
    
    # Swap rows k and p
    xor %r11, %r11          # j = 0
.L_swap_loop:
    cmp %r11, %r14          # j < n?
    jle .L_swap_loop_end
    
    # Calculate indices
    mov %r8, %r13
    imul %r14, %r13
    add %r11, %r13          # r13 = k*n + j
    
    mov %r9, %rax
    imul %r14, %rax
    add %r11, %rax          # rax = p*n + j
    
    # Swap
    movsd (%rsi,%r13,8), %xmm0
    movsd (%rsi,%rax,8), %xmm1
    movsd %xmm1, (%rsi,%r13,8)
    movsd %xmm0, (%rsi,%rax,8)
    
    inc %r11
    jmp .L_swap_loop
    
.L_swap_loop_end:
    
.L_no_swap:
    # Divide column: for (i = k+1; i < n; i++) A[i*n+k] /= A[k*n+k]
    mov %r8, %r13
    imul %r14, %r13
    add %r8, %r13           # r13 = k*n + k
    movsd (%rsi,%r13,8), %xmm1  # xmm1 = A[k*n+k]
    
    mov %r8, %r10           # i = k + 1
    inc %r10
    
.L_divide_loop:
    cmp %r10, %r15          # i < n?
    jle .L_divide_loop_end
    
    mov %r10, %r13
    imul %r14, %r13
    add %r8, %r13           # r13 = i*n + k
    
    movsd (%rsi,%r13,8), %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%r13,8)
    
    inc %r10
    jmp .L_divide_loop
    
.L_divide_loop_end:
    jmp .L_update_matrix
    
.L_zero_pivot:
    # else if (!info) info = k + 1
    cmp $0, %r12
    jne .L_update_matrix
    mov %r8, %r12
    inc %r12
    
.L_update_matrix:
    # Update submatrix: A[i*n+j] -= A[i*n+k] * A[k*n+j]
    # for (i = k+1; i < n; i++)
    mov %r8, %r10
    inc %r10
    
.L_update_i_loop:
    cmp %r10, %r15
    jle .L_update_i_loop_end
    
    # Load A[i*n+k]
    mov %r10, %r13
    imul %r14, %r13
    add %r8, %r13
    movsd (%rsi,%r13,8), %xmm2  # xmm2 = A[i*n+k]
    
    # for (j = k+1; j < n; j++)
    mov %r8, %r11
    inc %r11
    
.L_update_j_loop:
    cmp %r11, %r14
    jle .L_update_j_loop_end
    
    # Calculate A[i*n+j]
    mov %r10, %r13
    imul %r14, %r13
    add %r11, %r13          # r13 = i*n + j
    
    # Calculate A[k*n+j]
    mov %r8, %rax
    imul %r14, %rax
    add %r11, %rax          # rax = k*n + j
    
    movsd (%rsi,%r13,8), %xmm0  # xmm0 = A[i*n+j]
    movsd (%rsi,%rax,8), %xmm1  # xmm1 = A[k*n+j]
    mulsd %xmm2, %xmm1         # xmm1 = A[i*n+k] * A[k*n+j]
    subsd %xmm1, %xmm0         # xmm0 = A[i*n+j] - A[i*n+k] * A[k*n+j]
    movsd %xmm0, (%rsi,%r13,8)
    
    inc %r11
    jmp .L_update_j_loop
    
.L_update_j_loop_end:
    inc %r10
    jmp .L_update_i_loop
    
.L_update_i_loop_end:
    
    inc %r8                 # k++
    jmp .L_k_loop
    
.L_k_loop_end:
    mov %r12, %rax          # return info
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
