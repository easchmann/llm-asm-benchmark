.section .text
.global spmv
.type spmv, @function
spmv:
    # Load the 7th argument (y) from the stack
    movq    8(%rsp), %r10     # y = 7th argument
    # Save callee-saved register rbx (used for column index in inner loop)
    pushq   %rbx

    # Register assignment:
    # %rdi = nrows (preserved for outer loop bound)
    # %rsi = i (row index), initialize to 0
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # %r10 = y
    # %r11 = end (rowptr[i+1])
    # %rax = k (inner loop index, also start rowptr[i])
    # %rbx = col[k] (callee-saved, saved/restored)
    # xmm0 = sum (scalar double)
    # xmm1, xmm2 = temporaries

    xorq    %rsi, %rsi        # i = 0

.Louter:
    # Load rowptr[i] and rowptr[i+1]
    movq    (%rdx, %rsi, 8), %rax        # start = rowptr[i]
    movq    8(%rdx, %rsi, 8), %r11       # end   = rowptr[i+1]

    xorpd   %xmm0, %xmm0                 # sum = 0.0

    cmpq    %rax, %r11
    je      .Lstore                      # empty row

.Linner:
    # Load col[k] and val[k]
    movq    (%rcx, %rax, 8), %rbx        # col[k]
    movsd   (%r8, %rax, 8), %xmm1        # val[k]

    # Load x[col[k]]
    movsd   (%r9, %rbx, 8), %xmm2        # x[col[k]]

    # Multiply and accumulate
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rax                         # k++
    cmpq    %rax, %r11
    jne     .Linner

.Lstore:
    movsd   %xmm0, (%r10, %rsi, 8)       # y[i] = sum
    incq    %rsi                         # i++
    cmpq    %rsi, %rdi
    jne     .Louter

    popq    %rbx
    ret
.size spmv, .-spmv
