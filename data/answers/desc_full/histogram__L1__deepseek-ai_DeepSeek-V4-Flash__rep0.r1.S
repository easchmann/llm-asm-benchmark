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
    push %r15

    mov %rdi, %r14          # n
    mov %rdx, %r13          # nbins
    mov %rsi, %rbx          # data pointer
    mov %rcx, %r12          # hist pointer

    # Zero out hist using vectorized stores where possible
    mov %r12, %rax
    and $0x1f, %eax
    je .L_zero_aligned
    # Handle misalignment (at most 31 elements)
    neg %rax
    add $32, %rax
    shr $3, %rax
    cmp %rax, %r13
    cmova %r13, %rax
    mov %rax, %rbp
.L_zero_unaligned_loop:
    movq $0, (%r12)
    add $8, %r12
    dec %rbp
    jne .L_zero_unaligned_loop
    sub %rax, %r13
    jz .L_count_start

.L_zero_aligned:
    # Zero 4 longs at a time
    vpxor %ymm0, %ymm0, %ymm0
    mov %r13, %rax
    shr $2, %rax
    test %rax, %rax
    je .L_zero_tail
.L_zero_vec:
    vmovdqu %ymm0, (%r12)
    add $32, %r12
    dec %rax
    jne .L_zero_vec
    and $3, %r13d
.L_zero_tail:
    test %r13d, %r13d
    je .L_count_start
.L_zero_tail_loop:
    movq $0, (%r12)
    add $8, %r12
    dec %r13d
    jne .L_zero_tail_loop

.L_count_start:
    # r12 now points to the start of hist
    mov %r12, %rcx          # hist pointer for counting

    # Main counting loop
    mov %r14, %rax          # n
    test %rax, %rax
    je .L_done

.L_count_loop:
    mov (%rbx), %rdx        # data[i]
    lea (,%rdx,8), %rdx
    addq $1, (%rcx,%rdx)    # hist[data[i]]++
    add $8, %rbx
    dec %rax
    jne .L_count_loop

.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
