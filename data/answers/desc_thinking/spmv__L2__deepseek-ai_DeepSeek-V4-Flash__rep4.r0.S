.globl spmv
.text

spmv:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col
    # r8 = val, r9 = x, 8(%rsp) = y
    movq    %rdi, %r10          # nrows
    movq    %rsi, %r11          # ncols (unused in loop except for index bounds)
    movq    %rdx, %r12          # rowptr
    movq    %rcx, %r13          # col
    movq    %r8,  %r14          # val
    movq    %r9,  %r15          # x
    movq    8(%rsp), %rbx       # y

    xorl    %eax, %eax          # row = 0

.loop_rows:
    cmpq    %r10, %rax
    jge     .done

    # Load row start and end indices
    movq    (%r12,%rax,8), %rsi   # start
    movq    8(%r12,%rax,8), %rdi  # end
    cmpq    %rsi, %rdi
    je      .row_empty

    # Initialize accumulator to 0.0
    xorpd   %xmm0, %xmm0

    movq    %rsi, %r9            # j = start

.loop_elems:
    # Process one element at a time (simpler, correct)
    movq    (%r13,%r9,8), %rsi   # col[j]
    movsd   (%r14,%r9,8), %xmm1  # val[j]
    movsd   (%r15,%rsi,8), %xmm2 # x[col[j]]
    mulsd   %xmm1, %xmm2         # val[j] * x[col[j]]
    addsd   %xmm2, %xmm0         # acc += val[j] * x[col[j]]
    incq    %r9
    cmpq    %rdi, %r9
    jl      .loop_elems

    movsd   %xmm0, (%rbx,%rax,8) # y[row] = acc
    jmp     .next_row

.row_empty:
    movq    $0, (%rbx,%rax,8)    # y[row] = 0

.next_row:
    incq    %rax
    jmp     .loop_rows

.done:
    ret
