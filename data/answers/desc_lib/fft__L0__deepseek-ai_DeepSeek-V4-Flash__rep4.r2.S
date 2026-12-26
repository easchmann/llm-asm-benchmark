    .text
    .globl fft
    .type fft, @function

fft:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = n, rsi = tw, rdx = x, rcx = y

    # Compute bits = floor(log2(n))
    xor %r8d, %r8d
    mov %rdi, %r9
1:
    cmp $1, %r9
    jle 2f
    shr $1, %r9
    inc %r8d
    jmp 1b
2:
    # r8d = bits

    # First: bit-reversal permutation
    xor %r10d, %r10d        # i = 0
perm_loop:
    mov %r10d, %r12d        # r = 0 initially
    xor %ecx, %ecx          # b = 0
perm_bits:
    cmp %r8d, %ecx
    jge perm_done
    mov %r10d, %eax
    shr %cl, %eax
    and $1, %eax
    mov %r8d, %edx
    sub $1, %edx
    sub %ecx, %edx
    # shift eax left by (bits-1-b)
    mov %eax, %r11d
    shl %dl, %r11d
    or %r11d, %r12d
    inc %ecx
    jmp perm_bits
perm_done:
    # y[2*r] = x[2*i], y[2*r+1] = x[2*i+1]
    mov %r12d, %eax
    shl $1, %eax
    movsd (%rdx,%r10,8), %xmm0
    movsd %xmm0, (%rcx,%rax,8)
    movsd 8(%rdx,%r10,8), %xmm0
    movsd %xmm0, 8(%rcx,%rax,8)

    inc %r10d
    cmp %rdi, %r10
    jl perm_loop

    # Now the main FFT loop
    mov $2, %r15d           # len = 2
len_loop:
    cmp %rdi, %r15
    jg done
    mov %r15d, %r14d
    shr $1, %r14d           # half = len/2
    mov %rdi, %r13d
    xor %edx, %edx
    mov %r15d, %eax
    div %eax                # step = n / len in eax
    mov %eax, %r13d         # r13d = step

    xor %r12d, %r12d        # s = 0
s_loop:
    cmp %rdi, %r12d
    jge len_next
    xor %r11d, %r11d        # j = 0
j_loop:
    cmp %r14d, %r11d
    jge s_next
    # tw index = 2 * j * step
    mov %r11d, %eax
    imul %r13d, %eax
    shl $1, %eax
    # load tw[2*j*step] and tw[2*j*step+1]
    movsd (%rsi,%rax,8), %xmm2   # wr
    movsd 8(%rsi,%rax,8), %xmm3  # wi

    # a = y + 2*(s+j)
    mov %r12d, %eax
    add %r11d, %eax
    shl $1, %eax
    # b = a + 2*half
    mov %eax, %ebx
    add %r14d, %ebx
    add %r14d, %ebx

    # load b[0], b[1]
    movsd (%rcx,%rbx,8), %xmm0
    movsd 8(%rcx,%rbx,8), %xmm1

    # tr = wr*b0 - wi*b1
    movsd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm3, %xmm5
    mulsd %xmm1, %xmm5
    subsd %xmm5, %xmm4   # tr

    # ti = wr*b1 + wi*b0
    movsd %xmm2, %xmm5
    mulsd %xmm1, %xmm5
    movsd %xmm3, %xmm6
    mulsd %xmm0, %xmm6
    addsd %xmm6, %xmm5   # ti

    # load a[0], a[1]
    movsd (%rcx,%rax,8), %xmm6
    movsd 8(%rcx,%rax,8), %xmm7

    # b0 = a0 - tr, b1 = a1 - ti
    movsd %xmm6, %xmm0
    subsd %xmm4, %xmm0
    movsd %xmm0, (%rcx,%rbx,8)
    movsd %xmm7, %xmm1
    subsd %xmm5, %xmm1
    movsd %xmm1, 8(%rcx,%rbx,8)

    # a0 = a0 + tr, a1 = a1 + ti
    addsd %xmm4, %xmm6
    movsd %xmm6, (%rcx,%rax,8)
    addsd %xmm5, %xmm7
    movsd %xmm7, 8(%rcx,%rax,8)

    inc %r11d
    jmp j_loop
s_next:
    # s += len
    add %r15d, %r12d
    jmp s_loop
len_next:
    shl $1, %r15d
    jmp len_loop

done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size fft, .-fft
