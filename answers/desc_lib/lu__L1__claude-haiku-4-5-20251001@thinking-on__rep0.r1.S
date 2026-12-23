.section .text
.globl lu

lu:
    # rdi = n, rsi = A, rdx = ipiv
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    xor %rax, %rax          # info = 0
    xor %r8, %r8            # k = 0
    
.L_k_loop:
    cmp %rdi, %r8           # k >= n?
    jge .L_k_loop_end
    
    # Find pivot: p = argmax_{i>=k} |A[i][k]|
    mov %r8, %r9            # p = k
    
    # Calculate offset for A[k][k]: (k*n + k)
    mov %r8, %r11
    imulq %rdi, %r11        # r11 = k*n
    add %r8, %r11           # r11 = k*n + k
    lea (%rsi, %r11, 8), %r11  # r11 = &A[k][k]
    
    xorpd %xmm1, %xmm1      # Clear xmm1
    movsd (%r11), %xmm0     # xmm0 = A[k][k]
    andpd .LC_abs_mask(%rip), %xmm0  # xmm0 = |A[k][k]|
    movsd %xmm0, %xmm1      # xmm1 = |A[k][k]|
    
    mov %r8, %r10           # i = k
    
.L_find_pivot:
    cmp %rdi, %r10          # i >= n?
    jge .L_find_pivot_end
    
    # Calculate offset for A[i][k]
    mov %r10, %r11
    imulq %rdi, %r11
    add %r8, %r11           # r11 = i*n + k
    lea (%rsi, %r11, 8), %r11  # r11 = &A[i][k]
    
    movsd (%r11), %xmm0     # xmm0 = A[i][k]
    andpd .LC_abs_mask(%rip), %xmm0  # xmm0 = |A[i][k]|
    
    ucomisd %xmm1, %xmm0    # Compare |A[i][k]| with max
    jbe .L_find_pivot_skip
    
    movsd %xmm0, %xmm1      # Update max
    mov %r10, %r9           # p = i
    
.L_find_pivot_skip:
    inc %r10
    jmp .L_find_pivot
    
.L_find_pivot_end:
    # ipiv[k] = p
    movq %r9, (%rdx, %r8, 8)
    
    # Calculate offset for A[p][k]
    mov %r9, %r11
    imulq %rdi, %r11
    add %r8, %r11           # r11 = p*n + k
    lea (%rsi, %r11, 8), %r11  # r11 = &A[p][k]
    
    movsd (%r11), %xmm0     # xmm0 = A[p][k]
    
    # Check if A[p][k] != 0
    pxor %xmm2, %xmm2       # xmm2 = 0
    ucomisd %xmm2, %xmm0    # Compare A[p][k] with 0
    je .L_pivot_zero
    
    # A[p][k] != 0: swap rows k and p if k != p
    cmp %r9, %r8            # k == p?
    je .L_no_swap
    
    # Swap rows k and p
    xor %r10, %r10          # j = 0
.L_swap_loop:
    cmp %rdi, %r10          # j >= n?
    jge .L_swap_end
    
    # Calculate offsets for A[k][j] and A[p][j]
    mov %r8, %r11
    imulq %rdi, %r11
    add %r10, %r11
    lea (%rsi, %r11, 8), %r11  # r11 = &A[k][j]
    
    mov %r9, %r12
    imulq %rdi, %r12
    add %r10, %r12
    lea (%rsi, %r12, 8), %r12  # r12 = &A[p][j]
    
    movsd (%r11), %xmm0
    movsd (%r12), %xmm1
    
    movsd %xmm1, (%r11)
    movsd %xmm0, (%r12)
    
    inc %r10
    jmp .L_swap_loop
    
.L_swap_end:
.L_no_swap:
    
    # Divide A[i][k] by A[k][k] for i > k
    mov %r8, %r11
    imulq %rdi, %r11
    add %r8, %r11
    lea (%rsi, %r11, 8), %r11  # r11 = &A[k][k]
    
    movsd (%r11), %xmm0     # xmm0 = A[k][k]
    
    mov %r8, %r10
    inc %r10                # i = k+1
    
.L_divide_loop:
    cmp %rdi, %r10          # i >= n?
    jge .L_divide_end
    
    # Calculate offset for A[i][k]
    mov %r10, %r11
    imulq %rdi, %r11
    add %r8, %r11
    lea (%rsi, %r11, 8), %r11
    
    movsd (%r11), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r11)
    
    inc %r10
    jmp .L_divide_loop
    
.L_divide_end:
    jmp .L_update_matrix
    
.L_pivot_zero:
    # A[p][k] == 0: check if info == 0 and set it
    cmp $0, %rax
    jne .L_update_matrix
    
    mov %r8, %rax
    inc %rax                # info = k + 1
    
.L_update_matrix:
    # Update A[i][j] -= A[i][k] * A[k][j] for i,j > k
    mov %r8, %r10
    inc %r10                # i = k+1
    
.L_i_loop:
    cmp %rdi, %r10          # i >= n?
    jge .L_i_loop_end
    
    # Calculate offset for A[i][k]
    mov %r10, %r11
    imulq %rdi, %r11
    add %r8, %r11
    lea (%rsi, %r11, 8), %r11
    
    movsd (%r11), %xmm2     # xmm2 = A[i][k]
    
    mov %r8, %r11
    inc %r11                # j = k+1
    
.L_j_loop:
    cmp %rdi, %r11          # j >= n?
    jge .L_j_loop_end
    
    # Calculate offset for A[k][j]
    mov %r8, %r12
    imulq %rdi, %r12
    add %r11, %r12
    lea (%rsi, %r12, 8), %r12
    
    movsd (%r12), %xmm0
    
    # Calculate offset for A[i][j]
    mov %r10, %r12
    imulq %rdi, %r12
    add %r11, %r12
    lea (%rsi, %r12, 8), %r12
    
    movsd (%r12), %xmm1
    
    mulsd %xmm2, %xmm0
    subsd %xmm0, %xmm1
    
    movsd %xmm1, (%r12)
    
    inc %r11
    jmp .L_j_loop
    
.L_j_loop_end:
    inc %r10
    jmp .L_i_loop
    
.L_i_loop_end:
    inc %r8
    jmp .L_k_loop
    
.L_k_loop_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.section .rodata
.align 16
.LC_abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
