.section .rodata
.align 16
.L_abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.text
.globl lu
lu:
    push %rbp
    mov %rsp, %rbp
    
    push %rbx
    push %r12
    push %r13
    
    xor %eax, %eax      # info = 0
    cmp $1, %rdi
    jl .L_done
    
    movapd .L_abs_mask(%rip), %xmm7
    
    xor %r8, %r8        # k = 0
    
.L_k_loop:
    cmp %r8, %rdi
    jle .L_done
    
    # Find pivot
    mov %r8, %r9        # p = k
    mov %r8, %r10
    inc %r10             # i = k + 1
    
.L_pivot_loop:
    cmp %r10, %rdi
    jle .L_pivot_done
    
    # Calculate indices for A[k*n+k], A[i*n+k], A[p*n+k]
    mov %r8, %r11
    imul %rdi, %r11
    add %r8, %r11       # A[k*n + k]
    
    mov %r10, %r12
    imul %rdi, %r12
    add %r8, %r12       # A[i*n + k]
    
    mov %r9, %r13
    imul %rdi, %r13
    add %r8, %r13       # A[p*n + k]
    
    movsd (%rsi,%r12,8), %xmm0
    movsd (%rsi,%r13,8), %xmm1
    
    andpd %xmm7, %xmm0  # fabs(A[i*n + k])
    andpd %xmm7, %xmm1  # fabs(A[p*n + k])
    
    ucomisd %xmm1, %xmm0
    jbe .L_no_pivot_swap
    mov %r10, %r9
.L_no_pivot_swap:
    inc %r10
    jmp .L_pivot_loop
    
.L_pivot_done:
    movq %r9, (%rdx,%r8,8)  # ipiv[k] = p
    
    # Check if A[p*n + k] == 0.0
    mov %r9, %r11
    imul %rdi, %r11
    add %r8, %r11
    movsd (%rsi,%r11,8), %xmm0
    
    xorpd %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .L_zero_pivot
    
    # Swap rows if p != k
    cmp %r8, %r9
    je .L_no_swap
    
    xor %r10, %r10
.L_swap_loop:
    cmp %r10, %rdi
    jle .L_no_swap
    
    mov %r8, %r11
    imul %rdi, %r11
    add %r10, %r11
    
    mov %r9, %r12
    imul %rdi, %r12
    add %r10, %r12
    
    movsd (%rsi,%r11,8), %xmm0
    movsd (%rsi,%r12,8), %xmm1
    movsd %xmm1, (%rsi,%r11,8)
    movsd %xmm0, (%rsi,%r12,8)
    
    inc %r10
    jmp .L_swap_loop
    
.L_no_swap:
    # Divide A[i*n + k] by A[k*n + k]
    mov %r8, %r10
    inc %r10
    
.L_divide_loop:
    cmp %r10, %rdi
    jle .L_divide_done
    
    mov %r10, %r11
    imul %rdi, %r11
    add %r8, %r11
    
    mov %r8, %r12
    imul %rdi, %r12
    add %r8, %r12
    
    movsd (%rsi,%r11,8), %xmm0
    movsd (%rsi,%r12,8), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%r11,8)
    
    inc %r10
    jmp .L_divide_loop
    
.L_divide_done:
    jmp .L_update_sub
    
.L_zero_pivot:
    test %eax, %eax
    jne .L_update_sub
    mov %r8, %eax
    inc %eax
    
.L_update_sub:
    # Update submatrix: A[i*n + j] -= A[i*n + k] * A[k*n + j]
    mov %r8, %r10
    inc %r10
    
.L_i_loop:
    cmp %r10, %rdi
    jle .L_i_done
    
    mov %r8, %r11
    inc %r11
    
.L_j_loop:
    cmp %r11, %rdi
    jle .L_j_done
    
    mov %r10, %r12
    imul %rdi, %r12
    add %r11, %r12      # A[i*n + j]
    
    mov %r10, %r13
    imul %rdi, %r13
    add %r8, %r13       # A[i*n + k]
    
    mov %r8, %rbx
    imul %rdi, %rbx
    add %r11, %rbx      # A[k*n + j]
    
    movsd (%rsi,%r12,8), %xmm0
    movsd (%rsi,%r13,8), %xmm1
    movsd (%rsi,%rbx,8), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rsi,%r12,8)
    
    inc %r11
    jmp .L_j_loop
    
.L_j_done:
    inc %r10
    jmp .L_i_loop
    
.L_i_done:
    inc %r8
    jmp .L_k_loop
    
.L_done:
    pop %r13
    pop %r12
    pop %rbx
    leave
    ret
