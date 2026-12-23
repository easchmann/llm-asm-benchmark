.globl histogram
.type histogram, @function
.text

histogram:
    # Arguments:
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    push %rbp
    mov %rsp, %rbp

    # Save registers we use
    push %rbx
    push %r12
    push %r13
    push %r14

    # Zero out the histogram
    mov %rdx, %rax           # nbins
    xor %rbx, %rbx           # loop counter b = 0

    # Vectorized zeroing using AVX2 (8 longs per iteration)
    vpxor %ymm0, %ymm0, %ymm0   # zero vector
    mov %rdx, %r8
    shr $3, %r8                # number of 8-long chunks
    test %r8, %r8
    jz .Lzero_tail

.Lzero_loop:
    vmovdqu %ymm0, (%rcx,%rbx,8)
    add $8, %rbx
    dec %r8
    jnz .Lzero_loop

.Lzero_tail:
    # Handle remaining bins (0-7)
    mov %rdx, %r8
    and $7, %r8
    test %r8, %r8
    jz .Lmain_loop
.Lzero_tail_loop:
    movq $0, (%rcx,%rbx,8)
    inc %rbx
    dec %r8
    jnz .Lzero_tail_loop

.Lmain_loop:
    # n iterations, i = 0
    xor %rax, %rax            # i = 0

.Lmain_iter:
    cmp %rdi, %rax
    jge .Ldone

    mov (%rsi,%rax,8), %r8    # I := data[i]
    mov (%rcx,%r8,8), %r9     # hist[I]
    inc %r9                    # +1
    mov %r9, (%rcx,%r8,8)     # hist[I] = new value

    inc %rax
    jmp .Lmain_iter

.Ldone:
    # Restore registers
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size histogram, .-histogram
