.globl lu
.type lu, @function
lu:
    # rdi = n
    # rsi = A (double*)
    # rdx = ipiv (long*)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Load absolute value mask: clear sign bit
    lea .Labsmask(%rip), %rax
    movdqu (%rax), %xmm15
    
    xor %r8, %r8        # k = 0
    
.Lk_loop:
    cmp %r8, %rdi
    jge .Ldone
    
    # Find pivot: smallest i >= k with max |A[i*n+k]|
    mov %r8, %r10       # ipiv_k = k
    
    # Load |A[k*n+k]|
    mov %r8, %rax
    imul %rdi, %rax
    add %r8, %rax
    movsd (%rsi,%rax,8), %xmm1
    andpd %xmm15, %xmm1
    
    mov %r8, %r9
    inc %r9             # i = k+1
    
.Lfind_pivot:
    cmp %r9, %rdi
    jge .Lfind_done
    
    # Load |A[i*n+k]|
    mov %r9, %rax
    imul %rdi, %rax
    add %r8, %rax
    movsd (%rsi,%rax,8), %xmm0
    andpd %xmm15, %xmm0
    
    # Compare with current max
    comisd %xmm0, %xmm1
    jge .Lfind_skip
    
    movsd %xmm0, %xmm1
    mov %r9, %r10
    
.Lfind_skip:
    inc %r9
    jmp .Lfind_pivot
    
.Lfind_done:
    # Store pivot index
    mov %r10, (%rdx,%r8,8)
    
    # Check if pivot is zero
    xorpd %xmm0, %xmm0
    comisd %xmm0, %xmm1
    je .Lpivot_zero
    
    # Swap rows k and ipiv_k if necessary
    cmp %r8, %r10
    je .Lno_swap
    
    xor %r11, %r11
    
.Lswap:
    cmp %r11, %rdi
    jge .Lno_swap
    
    mov %r8, %rax
    imul %rdi, %rax
    add %r11, %rax
    
    mov %r10, %r12
    imul %rdi, %r12
    add %r11, %r12
    
    movsd (%rsi,%rax,8), %xmm0
    movsd (%rsi,%r12,8), %xmm1
    movsd %xmm1, (%rsi,%rax,8)
    movsd %xmm0, (%rsi,%r12,8)
    
    inc %r11
    jmp .Lswap
    
.Lno_swap:
    # Get pivot value
    mov %r8, %rax
    imul %rdi, %rax
    add %r8, %rax
    movsd (%rsi,%rax,8), %xmm0
    
    # Divide column k
    mov %r8, %r9
    inc %r9
    
.Ldiv:
    cmp %r9, %rdi
    jge .Ldiv_done
    
    mov %r9, %rax
    imul %rdi, %rax
    add %r8, %rax
    movsd (%rsi,%rax,8), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rax,8)
    
    inc %r9
    jmp .Ldiv
    
.Ldiv_done:
    # Eliminate below
    mov %r8, %r9
    inc %r9
    
.Lelim_i:
    cmp %r9, %rdi
    jge .Lelim_done
    
    mov %r8, %r11
    inc %r11
    
.Lelim_j:
    cmp %r11, %rdi
    jge .Lelim_i_next
    
    mov %r9, %rax
    imul %rdi, %rax
    add %r11, %rax
    
    mov %r9, %r12
    imul %rdi, %r12
    add %r8, %r12
    
    mov %r8, %r13
    imul %rdi, %r13
    add %r11, %r13
    
    movsd (%rsi,%rax,8), %xmm1
    movsd (%rsi,%r12,8), %xmm2
    movsd (%rsi,%r13,8), %xmm3
    mulsd %xmm2, %xmm3
    subsd %xmm3, %xmm1
    movsd %xmm1, (%rsi,%rax,8)
    
    inc %r11
    jmp .Lelim_j
    
.Lelim_i_next:
    inc %r9
    jmp .Lelim_i
    
.Lelim_done:
    inc %r8
    jmp .Lk_loop
    
.Lpivot_zero:
    mov %r8, %rax
    inc %rax
    jmp .Lreturn
    
.Ldone:
    xor %rax, %rax
    
.Lreturn:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF
