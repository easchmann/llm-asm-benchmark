.globl lu
.text
lu:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12            # r12 = n
    mov %rsi, %r13            # r13 = A
    mov %rdx, %r14            # r14 = ipiv
    xor %r15, %r15            # r15 = return value
    
    test %r12, %r12
    jle .Lu_done
    
    xor %rbx, %rbx            # rbx = k
    
.Lu_col_loop:
    cmp %rbx, %r12
    jge .Lu_done
    
    # Find pivot row with max |A[i*n+k]| for i in [k, n)
    mov %rbx, %r8             # r8 = p
    
    # Get |A[k*n+k]|
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm1
    andpd .Lsign_mask(%rip), %xmm1
    
    lea 1(%rbx), %r9
    
.Lu_pivot_loop:
    cmp %r9, %r12
    jge .Lu_pivot_done
    
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm0
    andpd .Lsign_mask(%rip), %xmm0
    
    ucomisd %xmm1, %xmm0
    jbe .Lu_pivot_next
    
    movsd %xmm0, %xmm1
    mov %r9, %r8
    
.Lu_pivot_next:
    inc %r9
    jmp .Lu_pivot_loop
    
.Lu_pivot_done:
    xorpd %xmm0, %xmm0
    ucomisd %xmm0, %xmm1
    je .Lu_zero_column
    
    mov %r8, (%r14, %rbx, 8)
    
    cmp %rbx, %r8
    je .Lu_no_swap
    
    xor %r9, %r9
    
.Lu_swap_loop:
    cmp %r9, %r12
    jge .Lu_no_swap
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd (%r13, %rax, 8), %xmm1
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd %xmm1, (%r13, %rax, 8)
    
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    movsd %xmm0, (%r13, %rax, 8)
    
    inc %r9
    jmp .Lu_swap_loop
    
.Lu_no_swap:
    mov %rbx, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    lea 1(%rbx), %r9
    
.Lu_divide_loop:
    cmp %r9, %r12
    jge .Lu_eliminate
    
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%r13, %rax, 8)
    
    inc %r9
    jmp .Lu_divide_loop
    
.Lu_eliminate:
    lea 1(%rbx), %r9
    
.Lu_elim_row_loop:
    cmp %r9, %r12
    jge .Lu_next_column
    
    mov %r9, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm2
    
    lea 1(%rbx), %r10
    
.Lu_elim_col_loop:
    cmp %r10, %r12
    jge .Lu_elim_row_next
    
    mov %rbx, %rax
    imul %r12, %rax
    add %r10, %rax
    movsd (%r13, %rax, 8), %xmm0
    
    mov %r9, %rax
    imul %r12, %rax
    add %r10, %rax
    movsd (%r13, %rax, 8), %xmm1
    
    movsd %xmm2, %xmm3
    mulsd %xmm0, %xmm3
    subsd %xmm3, %xmm1
    movsd %xmm1, (%r13, %rax, 8)
    
    inc %r10
    jmp .Lu_elim_col_loop
    
.Lu_elim_row_next:
    inc %r9
    jmp .Lu_elim_row_loop
    
.Lu_next_column:
    inc %rbx
    jmp .Lu_col_loop
    
.Lu_zero_column:
    mov %rbx, %r15
    inc %r15
    mov %rbx, (%r14, %rbx, 8)
    inc %rbx
    jmp .Lu_col_loop
    
.Lu_done:
    mov %r15, %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.data
.Lsign_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
