.globl spmv
.type spmv, @function
spmv:
    /* System V AMD64 calling convention:
       rdi = nrows
       rsi = ncols (unused)
       rdx = rowptr
       rcx = col
       r8  = val
       r9  = x
       stack[8] = y (7th argument)
    */

    /* Load y pointer before modifying stack */
    movq    8(%rsp), %r10          # y

    /* Save callee-saved registers we use */
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* Register assignment:
       r11  = row index i
       r12  = element count for current row (end - start)
       r13  = inner index j (current nonzero index)
       r14  = column index col[j]
       r10  = y pointer
       rdx  = rowptr
       rcx  = col
       r8   = val
       r9   = x
       rdi  = nrows (loop bound)
       xmm0 = accumulator sum
       xmm1 = val[j]
       xmm2 = x[col[j]]
    */

    xorq    %r11, %r11             # i = 0
    testq   %rdi, %rdi
    jle     .Lend                  # nrows >= 1 per spec, but safe

.Louter:
    /* Load rowptr[i] and rowptr[i+1], compute count = end - start */
    movq    (%rdx, %r11, 8), %r13          # j = rowptr[i]
    movq    8(%rdx, %r11, 8), %r12         # r12 = rowptr[i+1]
    subq    %r13, %r12                     # r12 = count = end - start
    jle     .Lstore_zero                   # if count <= 0, row is empty

    /* Initialize accumulator */
    xorpd   %xmm0, %xmm0                   # sum = 0.0

.Linner:
    /* Load val[j] */
    movsd   (%r8, %r13, 8), %xmm1          # val[j]

    /* Load col[j] */
    movq    (%rcx, %r13, 8), %r14          # col[j]

    /* Load x[col[j]] */
    movsd   (%r9, %r14, 8), %xmm2          # x[col[j]]

    /* Multiply and accumulate: sum += val[j] * x[col[j]] */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %r13                           # j++
    decq    %r12                           # count--
    jnz     .Linner                        # while count != 0

    jmp     .Lstore_result

.Lstore_zero:
    xorpd   %xmm0, %xmm0                   # sum = 0.0 for empty row

.Lstore_result:
    /* Store result y[i] = sum */
    movsd   %xmm0, (%r10, %r11, 8)

    incq    %r11                           # i++
    cmpq    %r11, %rdi
    jl      .Louter                        # while i < nrows

.Lend:
    /* Restore callee-saved registers */
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size spmv, .-spmv
