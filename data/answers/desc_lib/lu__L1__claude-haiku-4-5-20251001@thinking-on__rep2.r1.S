.globl lu
lu:
    # Arguments: rdi = n, rsi = A, rdx = ipiv
    # Return: eax = info
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    
    xor %r8d, %r8d      # r8d = info (initialized to 0)
    xor %r9d, %r9d      # r9d = k (column counter)
    
.column_loop:
    cmp %rdi, %r9       # k >= n?
    jge .done
    
    # Find pivot: p = argmax(i >= k) |A[i][k]|
    mov %r9, %r10       # p = k (initialize)
    
    # Load |A[k][k]|
    mov %r9, %rax
    imul %rdi, %rax     # rax = k * n
    add %r9, %rax       # rax = k * n + k
    movsd (%rsi, %rax, 8), %xmm0  # xmm0 = A[k][k]
    
    # Compute absolute value: clear sign bit
    movsd %xmm0, %xmm5
    pxor %xmm1, %xmm1
    cmpltsd %xmm5, %xmm1  # xmm1 = (xmm5 < 0) ? all_ones : 0
    movapd %xmm5, %xmm4
    xorpd %xmm1, %xmm4    # Negate if needed
    minsd %xmm5, %xmm4
    maxsd %xmm4, %xmm0    # xmm0 = |A[k][k]|
    
    mov %r9, %r11
    inc %r11             # r11 = k+1 (row counter)
    
.find_pivot_loop:
    cmp %rdi, %r11       # i >= n?
    jge .pivot_found
    
    # Load A[i][k]
    mov %r11, %rax
    imul %rdi, %rax      # rax = i * n
    add %r9, %rax        # rax = i * n + k
    movsd (%rsi, %rax, 8), %xmm2  # xmm2 = A[i][k]
    
    # Compute absolute value of A[i][k]
    movsd %xmm2, %xmm4
    pxor %xmm3, %xmm3
    cmpltsd %xmm4, %xmm3  # xmm3 = (xmm4 < 0) ? all_ones : 0
    movapd %xmm4, %xmm5
    xorpd %xmm3, %xmm5    # Negate if negative
    minsd %xmm4, %xmm5
    maxsd %xmm5, %xmm2    # xmm2 = |A[i][k]|
    
    # Compare: if |A[i][k]| > max, update
    comisd %xmm0, %xmm2  # compare max_abs with |A[i][k]|
    jae .no_new_pivot    # jump if max_abs >= |A[i][k]|
    
    movapd %xmm2, %xmm0  # update max
    mov %r11, %r10       # update p
    
.no_new_pivot:
    inc %r11
    jmp .find_pivot_loop
    
.pivot_found:
    # ipiv[k] = p
    mov %r10, (%rdx, %r9, 8)
    
    # Get A[p][k]
    mov %r10, %rax
    imul %rdi, %rax
    add %r9, %rax
    movsd (%rsi, %rax, 8), %xmm0  # xmm0 = A[p][k]
    
    # Check if A[p][k] == 0
    pxor %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .zero_pivot
    
    # Non-zero pivot: swap rows k and p if necessary
    cmp %r9, %r10
    je .no_row_swap
    
    mov %r9, %r11       # j = 0 (column counter for swap)
.swap_rows:
    cmp %rdi, %r11
    jge .no_row_swap
    
    # Swap A[k][j] and A[p][j]
    mov %r9, %rax
    imul %rdi, %rax
    add %r11, %rax
    movsd (%rsi, %rax, 8), %xmm2  # xmm2 = A[k][j]
    
    mov %r10, %rax
    imul %rdi, %rax
    add %r11, %rax
    movsd (%rsi, %rax, 8), %xmm3  # xmm3 = A[p][j]
    
    mov %r9, %rax
    imul %rdi, %rax
    add %r11, %rax
    movsd %xmm3, (%rsi, %rax, 8)  # A[k][j] = A[p][j]
    
    mov %r10, %rax
    imul %rdi, %rax
    add %r11, %rax
    movsd %xmm2, (%rsi, %rax, 8)  # A[p][j] = A[k][j]
    
    inc %r11
    jmp .swap_rows
    
.no_row_swap:
    # Scale column k: A[i][k] /= A[k][k]
    mov %r9, %rax
    imul %rdi, %rax
    add %r9, %rax
    movsd (%rsi, %rax, 8), %xmm0  # xmm0 = A[k][k]
    
    mov %r9, %r11
    inc %r11             # r11 = k+1 (row counter)
    
.scale_loop:
    cmp %rdi, %r11
    jge .scale_done
    
    mov %r11, %rax
    imul %rdi, %rax
    add %r9, %rax
    movsd (%rsi, %rax, 8), %xmm1
    divsd %xmm0, %xmm1   # xmm1 = A[i][k] / A[k][k]
    movsd %xmm1, (%rsi, %rax, 8)
    
    inc %r11
    jmp .scale_loop
    
.zero_pivot:
    # A[p][k] == 0: if info not set, set info = k+1
    test %r8d, %r8d
    jnz .scale_done
    mov %r9, %r8
    inc %r8              # info = k + 1
    
.scale_done:
    # Update submatrix: A[i][j] -= A[i][k] * A[k][j]
    mov %r9, %r11
    inc %r11             # r11 = k+1 (row counter)
    
.update_i:
    cmp %rdi, %r11
    jge .next_col
    
    mov %r9, %r12
    inc %r12             # r12 = k+1 (column counter)
    
.update_j:
    cmp %rdi, %r12
    jge .next_i
    
    # Load A[i][k]
    mov %r11, %rax
    imul %rdi, %rax
    add %r9, %rax
    movsd (%rsi, %rax, 8), %xmm0
    
    # Load A[k][j]
    mov %r9, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd (%rsi, %rax, 8), %xmm1
    
    # Compute product
    mulsd %xmm1, %xmm0   # xmm0 = A[i][k] * A[k][j]
    
    # Load A[i][j]
    mov %r11, %rax
    imul %rdi, %rax
    add %r12, %rax
    movsd (%rsi, %rax, 8), %xmm2
    
    # Update: A[i][j] -= product
    subsd %xmm0, %xmm2
    movsd %xmm2, (%rsi, %rax, 8)
    
    inc %r12
    jmp .update_j
    
.next_i:
    inc %r11
    jmp .update_i
    
.next_col:
    inc %r9
    jmp .column_loop
    
.done:
    mov %r8d, %eax       # return info
    
    pop %r12
    pop %rbx
    pop %rbp
    ret
