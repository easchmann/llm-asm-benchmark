.section .text
.globl spmv
.type spmv, @function
spmv:
    # Load y (7th argument) from the stack
    movq    8(%rsp), %r10

.Louter:
    # Load rowptr[i] (start) and rowptr[i+1] (end)
    movq    (%rdx), %rax          # k = rowptr[i]
    movq    8(%rdx), %rsi         # end = rowptr[i+1]

    # Zero the accumulator
    vxorpd  %xmm0, %xmm0, %xmm0

.Linner:
    cmpq    %rsi, %rax
    jge     .Linner_end           # if k >= end, row is done

    # Load column index and value
    movq    (%rcx,%rax,8), %r11   # col[k]
    vmovsd  (%r8,%rax,8), %xmm1   # val[k]

    # Multiply by x[col[k]] and accumulate
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax                  # k++
    jmp     .Linner

.Linner_end:
    # Store result y[i]
    vmovsd  %xmm0, (%r10)

    # Advance to next row
    addq    $8, %rdx              # rowptr++
    addq    $8, %r10              # y++

    decq    %rdi                  # nrows--
    jnz     .Louter

    ret
.size spmv, .-spmv
