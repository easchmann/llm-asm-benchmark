.text
.global spmv
.type spmv, @function

spmv:
    # Load y from stack (7th argument)
    mov 8(%rsp), %r10          # y = *stack

    # Registers:
    # %rdi = nrows (row counter)
    # %rsi = ncols (unused, will be overwritten)
    # %rdx = rowptr cursor (starts at rowptr)
    # %rcx = col base
    # %r8  = val base
    # %r9  = x base
    # %r10 = y cursor
    # %r11 = start / temporary for column index
    # %rax = inner loop index j
    # %xmm0 = accumulator (sum)

    test %rdi, %rdi
    jle .Lend

.Lrow_loop:
    mov (%rdx), %r11           # start = rowptr[i]
    mov 8(%rdx), %rsi          # end   = rowptr[i+1]
    add $8, %rdx               # advance rowptr cursor

    xorpd %xmm0, %xmm0         # sum = 0.0

    cmp %r11, %rsi
    jle .Lstore                # empty row if end <= start

    mov %r11, %rax             # j = start

.Linner_loop:
    movsd (%r8,%rax,8), %xmm1          # val[j]
    mov (%rcx,%rax,8), %r11            # col[j] (reuse r11)
    movsd (%r9,%r11,8), %xmm2          # x[col[j]]
    mulsd %xmm2, %xmm1                 # val[j] * x[col[j]]
    addsd %xmm1, %xmm0                 # sum += ...
    inc %rax
    cmp %rax, %rsi
    jl .Linner_loop

.Lstore:
    movsd %xmm0, (%r10)                # y[i] = sum
    add $8, %r10                       # advance y cursor
    dec %rdi
    jnz .Lrow_loop

.Lend:
    ret
