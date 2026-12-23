.text
.globl spmv
.type spmv, @function
spmv:
    # Load the seventh argument, y, from the stack.
    movq    8(%rsp), %r10

.Lrow_loop:
    # rax = k = rowptr[i], rsi = end = rowptr[i+1].
    movq    (%rdx), %rax
    movq    8(%rdx), %rsi

    # sum = 0.0; this also handles empty rows correctly.
    vxorpd  %xmm0, %xmm0, %xmm0

    cmpq    %rsi, %rax
    jge     .Lrow_done

.Lnonzero_loop:
    # xmm1 = val[k] * x[col[k]].
    movq    (%rcx,%rax,8), %r11
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1

    # Accumulate in increasing order of k.
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lnonzero_loop

.Lrow_done:
    # y[i] = sum, then advance to the next row.
    vmovsd  %xmm0, (%r10)
    addq    $8, %rdx
    addq    $8, %r10
    decq    %rdi
    jnz     .Lrow_loop

    vzeroupper
    ret

.size spmv, .-spmv
.section .note.GNU-stack,"",@progbits
