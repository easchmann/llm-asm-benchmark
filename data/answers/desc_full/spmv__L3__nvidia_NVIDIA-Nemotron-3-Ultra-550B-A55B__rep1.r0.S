.globl spmv
.type spmv, @function
spmv:
    /* Load y pointer (7th argument) from stack before pushing anything */
    movq    8(%rsp), %r10          # y = stack[1]

    /* Save callee-saved register %r12 (used for row end pointer) */
    pushq   %r12

    /* Register assignment:
       %rdi = nrows
       %rsi = ncols (will be clobbered, used as temporary for column index)
       %rdx = rowptr
       %rcx = col
       %r8  = val
       %r9  = x
       %r10 = y
       %r11 = row index i
       %rax = inner index j
       %r12 = row end (rowptr[i+1])
       %xmm0 = accumulator
       %xmm1, %xmm2 = temporaries
    */

    xorq    %r11, %r11             # i = 0
    cmpq    $0, %rdi
    jle     .Lend                  # nrows >= 1 per spec, but safe

.Louter:
    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%rdx, %r11, 8), %rax          # j = rowptr[i]
    movq    8(%rdx, %r11, 8), %r12         # end = rowptr[i+1]

    cmpq    %r12, %rax
    jge     .Lempty_row                    # empty row

    xorpd   %xmm0, %xmm0                   # sum = 0.0

.Linner:
    /* Load val[j] */
    movsd   (%r8, %rax, 8), %xmm1          # val[j]

    /* Load col[j] into %rsi (clobbers ncols, which is unused) */
    movq    (%rcx, %rax, 8), %rsi          # col[j]

    /* Load x[col[j]] */
    movsd   (%r9, %rsi, 8), %xmm2          # x[col[j]]

    /* Multiply and accumulate */
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rax                           # j++
    cmpq    %rax, %r12
    jl      .Linner

.Lempty_row:
    /* Store result y[i] = sum */
    movsd   %xmm0, (%r10, %r11, 8)

    incq    %r11                           # i++
    cmpq    %r11, %rdi
    jl      .Louter

.Lend:
    popq    %r12
    ret

.size spmv, .-spmv
