    .text
    .p2align 4
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # r10 = row stride in bytes, r8 = current row, rax = row index i
    movq    %rdi, %r10
    salq    $3, %r10
    movq    %rsi, %r8
    xorl    %eax, %eax

.Lrow_loop:
    xorpd   %xmm0, %xmm0          # sum = 0.0
    xorl    %r9d, %r9d            # j = 0

.Ldot_loop:
    movsd   (%r8,%r9,8), %xmm1    # L[i*n + j]
    mulsd   (%rdx,%r9,8), %xmm1   # multiply by x[j]
    addsd   %xmm1, %xmm0
    incq    %r9
    cmpq    %rax, %r9
    jle     .Ldot_loop             # continue while j <= i

    movsd   %xmm0, (%rcx,%rax,8)  # y[i] = sum
    addq    %r10, %r8             # advance to the next matrix row
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lrow_loop

    ret
    .size trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
