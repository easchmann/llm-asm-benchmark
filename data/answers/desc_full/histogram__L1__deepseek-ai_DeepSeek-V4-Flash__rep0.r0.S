.globl histogram
.text

histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    
    # Save arguments
    mov %rdi, %r14          # n
    mov %rdx, %r13          # nbins
    
    # Zero out hist using vectorized stores where possible
    xor %eax, %eax
    mov %rcx, %r12          # hist pointer
    mov %rdx, %rbp          # nbins

    # Align to 32 bytes for vector stores
    mov %rcx, %rax
    and $0x1f, %eax
    je .L_zero_avx
    # Handle misalignment (at most 31 elements)
    neg %rax
    add $32, %rax
    shr $3, %rax
    cmp %rax, %rbp
    cmova %rbp, %rax
    mov %rax, %rbx
.L_zero_loop:
    movq $0, (%r12)
    add $8, %r12
    dec %rbx
    jne .L_zero_loop
    sub %rax, %rbp
    jz .L_count_start
    
.L_zero_avx:
    # Zero 4 longs at a time
    vpxor %ymm0, %ymm0, %ymm0
    mov %rbp, %rax
    shr $2, %rax
    test %rax, %rax
    je .L_zero_tail
.L_zero_vec:
    vmovdqu %ymm0, (%r12)
    add $32, %r12
    dec %rax
    jne .L_zero_vec
    and $3, %ebp
.L_zero_tail:
    test %ebp, %ebp
    je .L_count_start
.L_zero_tail_loop:
    movq $0, (%r12)
    add $8, %r12
    dec %ebp
    jne .L_zero_tail_loop

.L_count_start:
    # Loop over data
    mov %rsi, %rbx          # data pointer
    mov %r14, %rcx          # n
    xor %eax, %eax
    
.L_count_loop:
    test %rcx, %rcx
    je .L_done
    mov (%rbx), %rdx        # data[i]
    lea (,%rdx,8), %rdx
    addq $1, (%r12,%rdx)    # hist[data[i]]++
    add $8, %rbx
    dec %rcx
    jmp .L_count_loop

.L_done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
