    .text
    .globl fft
    .type fft, @function
fft:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # log2(n) -> r8
    bsfq %rdi, %r8

    # bit-reversal copy: y[rev(j)] = x[j]
    xorq %r9, %r9
.Lbr_outer:
    cmpq %rdi, %r9
    jae .Lbr_done
    movq %r9, %rax
    xorq %r10, %r10
    movq %r8, %r11
.Lbr_inner:
    testq %r11, %r11
    jz .Lbr_store
    movq %rax, %rbx
    andq $1, %rbx
    leaq (%rbx,%r10,2), %r10
    shrq $1, %rax
    decq %r11
    jmp .Lbr_inner
.Lbr_store:
    movq %r9, %rbx
    shlq $4, %rbx
    movups (%rdx,%rbx), %xmm0
    shlq $4, %r10
    movups %xmm0, (%rcx,%r10)
    incq %r9
    jmp .Lbr_outer
.Lbr_done:

    # butterfly stages
    movq $2, %r8            # len
    movq %rdi, %r10
    shrq $1, %r10           # stride = n/len
.Lstage:
    cmpq %rdi, %r8
    ja .Lend
    movq %r8, %r9
    shrq $1, %r9            # half
    movq %r9, %r15
    shlq $4, %r15           # half*16
    movq %r10, %r14
    shlq $4, %r14           # stride*16
    xorq %r11, %r11         # i
.Lgroup:
    movq %r11, %rbx
    shlq $4, %rbx
    addq %rcx, %rbx         # p
    leaq (%rbx,%r15), %rax  # q
    movq %rsi, %r13         # twiddle ptr
    xorq %r12, %r12         # k
.Lk:
    movsd (%r13), %xmm0
    movsd 8(%r13), %xmm1
    movsd (%rax), %xmm2
    movsd 8(%rax), %xmm3
    movapd %xmm2, %xmm4
    mulsd %xmm0, %xmm4
    movapd %xmm3, %xmm5
    mulsd %xmm1, %xmm5
    subsd %xmm5, %xmm4      # real
    mulsd %xmm1, %xmm2
    mulsd %xmm0, %xmm3
    addsd %xmm3, %xmm2      # imag
    movsd (%rbx), %xmm6
    movsd 8(%rbx), %xmm7
    movapd %xmm6, %xmm8
    movapd %xmm7, %xmm9
    addsd %xmm4, %xmm6
    subsd %xmm4, %xmm8
    addsd %xmm2, %xmm7
    subsd %xmm2, %xmm9
    movsd %xmm6, (%rbx)
    movsd %xmm7, 8(%rbx)
    movsd %xmm8, (%rax)
    movsd %xmm9, 8(%rax)
    addq $16, %rbx
    addq $16, %rax
    addq %r14, %r13
    incq %r12
    cmpq %r9, %r12
    jb .Lk
    addq %r8, %r11
    cmpq %rdi, %r11
    jb .Lgroup
    shlq $1, %r8
    shrq $1, %r10
    jmp .Lstage
.Lend:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
