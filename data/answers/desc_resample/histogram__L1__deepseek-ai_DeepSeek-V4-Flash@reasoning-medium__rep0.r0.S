    .text
    .globl histogram
    .type histogram, @function
histogram:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save hist pointer (original argument in rcx) into rbx
    mov %rcx, %rbx

    # Zero out hist array
    mov %rdx, %r10          # r10 = nbins
    mov %r10, %r11
    shr $2, %r11            # number of 4-long chunks (32 bytes each)
    vpxor %ymm0, %ymm0, %ymm0
.Lzero_vec_loop:
    test %r11, %r11
    jz .Lzero_vec_done
    vmovdqu %ymm0, (%rcx)
    add $32, %rcx
    dec %r11
    jmp .Lzero_vec_loop
.Lzero_vec_done:
    # Handle remaining 0-3 long integers
    mov %r10, %r11
    and $3, %r11
    xor %eax, %eax          # zero
.Lzero_rem_loop:
    test %r11, %r11
    jz .Lzero_done
    movq %rax, (%rcx)
    add $8, %rcx
    dec %r11
    jmp .Lzero_rem_loop
.Lzero_done:

    # Counting loop
    # rdi = n, rsi = data, rbx = hist (base address)
    mov %rdi, %r13          # r13 = n
    mov %r13, %r14
    and $3, %r14            # r14 = n % 4
    mov %r13, %r15
    sub %r14, %r15          # r15 = n - (n%4)  (multiple of 4)
    xor %r12, %r12          # i = 0

.Lcount_main:
    cmp %r15, %r12
    jge .Lcount_rem
    mov (%rsi,%r12,8), %rax
    incq (%rbx,%rax,8)
    mov 8(%rsi,%r12,8), %rax
    incq (%rbx,%rax,8)
    mov 16(%rsi,%r12,8), %rax
    incq (%rbx,%rax,8)
    mov 24(%rsi,%r12,8), %rax
    incq (%rbx,%rax,8)
    add $4, %r12
    jmp .Lcount_main

.Lcount_rem:
    mov %r14, %r11
    test %r11, %r11
    jz .Lcount_done
.Lcount_rem_loop:
    mov (%rsi,%r12,8), %rax
    incq (%rbx,%rax,8)
    inc %r12
    dec %r11
    jnz .Lcount_rem_loop

.Lcount_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size histogram, .-histogram
