# spmv.S — CSR sparse matrix times dense vector (y = A * x)
# GNU assembler, AT&T syntax, x86-64 Linux (System V ABI).

    .text
    .globl spmv
    .type  spmv, @function
spmv:
    push   %r12
    push   %r13
    push   %r14
    mov    32(%rsp), %r10           # y (stack arg)

    mov    %rdx, %r14               # rowptr
    mov    %rcx, %r12               # col
    mov    %r8,  %r13               # val
    # r9 = x, rdi = nrows

.Lrow_loop:
    mov    (%r14), %rsi             # start = rowptr[i]
    mov    8(%r14), %r11            # end   = rowptr[i+1]
    add    $8, %r14
    sub    %rsi, %r11               # count = end - start

    vxorpd %xmm5, %xmm5, %xmm5      # row accumulator

    test   %r11, %r11
    jz     .Lrow_done
    .p2align 4
.Lnz_loop:
    mov    (%r12), %rax             # col[k]
    vmovsd (%r13), %xmm1            # val[k]
    vmulsd (%r9,%rax,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm5, %xmm5
    add    $8, %r12
    add    $8, %r13
    dec    %r11
    jnz    .Lnz_loop

.Lrow_done:
    vmovsd %xmm5, (%r10)            # y[i]
    add    $8, %r10

    dec    %rdi
    jnz    .Lrow_loop

    vzeroupper
    pop    %r14
    pop    %r13
    pop    %r12
    ret
    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
