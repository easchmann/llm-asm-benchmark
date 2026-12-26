.section .text
.globl spmv
.type spmv, @function
spmv:
    # Arguments (System V AMD64 ABI):
    #   rdi = nrows
    #   rsi = ncols (unused)
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   [rsp+8] = y  (7th argument on stack)

    movq    8(%rsp), %r10          # y pointer (caller-saved)
    movq    %rdi, %r11             # nrows counter (caller-saved)

    testq   %r11, %r11
    jz      .Lend                  # nrows == 0 (spec says >=1, but safe)

.Louter_loop:
    movq    (%rdx), %rax           # start = rowptr[i]
    movq    8(%rdx), %rsi          # end   = rowptr[i+1]
    addq    $8, %rdx               # advance rowptr for next row

    xorpd   %xmm0, %xmm0           # sum = 0.0

    cmpq    %rsi, %rax
    jge     .Lstore_sum            # empty row (start >= end)

.Linner_loop:
    # Load col[k] into rdi (caller-saved, free to use)
    movq    (%rcx,%rax,8), %rdi
    # Load x[col[k]] into xmm1
    movsd   (%r9,%rdi,8), %xmm1
    # Multiply by val[k]
    mulsd   (%r8,%rax,8), %xmm1
    # Accumulate
    addsd   %xmm1, %xmm0

    incq    %rax                   # k++
    cmpq    %rsi, %rax             # compare k with end
    jl      .Linner_loop           # if (k < end) continue

.Lstore_sum:
    movsd   %xmm0, (%r10)          # y[i] = sum
    addq    $8, %r10               # advance y pointer

    decq    %r11                   # decrement row counter
    jnz     .Louter_loop           # if (rows left) continue

.Lend:
    ret
.size spmv, .-spmv
