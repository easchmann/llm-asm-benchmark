.globl spmv
.type spmv, @function
spmv:
    /* System V AMD64 calling convention:
       rdi = nrows
       rsi = ncols
       rdx = rowptr
       rcx = col
       r8  = val
       r9  = x
       stack[0] = return address
       stack[8] = y (7th argument)
    */
    
    /* Load y from stack before pushing callee-saved registers */
    movq    8(%rsp), %r10          # y pointer
    
    /* Save callee-saved registers we'll use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    /* Register assignment:
       rdi  = nrows (loop counter for rows)
       r11  = row index i
       rdx  = rowptr
       rcx  = col
       r8   = val
       r9   = x
       r10  = y
       r12  = row end (rowptr[i+1])
       r13  = inner index j
       xmm0 = accumulator sum
       xmm1 = val[j]
       xmm2 = x[col[j]]
    */
    
    xorq    %r11, %r11             # i = 0
    testq   %rdi, %rdi
    jle     .Lend                  # nrows >= 1 per spec, but safe
    
.Louter:
    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%rdx, %r11, 8), %r13          # j = rowptr[i]
    movq    8(%rdx, %r11, 8), %r12         # end = rowptr[i+1]
    
    /* Initialize accumulator */
    xorpd   %xmm0, %xmm0                   # sum = 0.0
    
    /* Check for empty row */
    cmpq    %r13, %r12
    jle     .Lstore_result                 # if end <= start, row is empty
    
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
    cmpq    %r13, %r12
    jg      .Linner                        # while j < end (jg = jump if greater, signed)
    
.Lstore_result:
    /* Store result y[i] = sum */
    movsd   %xmm0, (%r10, %r11, 8)
    
    incq    %r11                           # i++
    cmpq    %r11, %rdi
    jl      .Louter                        # while i < nrows
    
.Lend:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spmv, .-spmv
