.globl spmv
.text

spmv:
    # rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col
    # r8 = val, r9 = x, 8(%rsp) = y

    # Preserve callee-saved registers we use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers so they survive
    movq    %rdi, %r12          # nrows
    movq    %rsi, %r13          # ncols (unused except maybe not)
    movq    %rdx, %r14          # rowptr
    movq    %rcx, %r15          # col
    # r8 (val) and r9 (x) can stay in volatile registers
    movq    %r8,  %rbx          # val
    movq    %r9,  %r10          # x (use r10, caller-saved)
    movq    8(%rsp), %r11       # y (after pushes, offset = 8 + 5*8 = 48? we need to adjust)
    # Actually we have pushed 5 registers: that's 40 bytes.
    # Original 8(%rsp) is now at 8 + 40 = 48(%rsp) at function entry.
    # But inside after pushes, %rsp has been decremented by 40.
    # So original 8(%rsp) is now at 8+40 = 48(%rsp).
    movq    48(%rsp), %r11      # y

    xorl    %eax, %eax          # row = 0

.loop_rows:
    cmpq    %r12, %rax
    jge     .done

    # Load row start and end indices
    movq    (%r14,%rax,8), %rsi   # start
    movq    8(%r14,%rax,8), %rdi  # end
    cmpq    %rsi, %rdi
    je      .row_empty

    # Initialize accumulator to 0.0
    xorpd   %xmm0, %xmm0

    movq    %rsi, %r9            # j = start

.loop_elems:
    # Process one element at a time (simpler, correct)
    movq    (%r15,%r9,8), %rsi   # col[j]
    movsd   (%rbx,%r9,8), %xmm1  # val[j]
    movsd   (%r10,%rsi,8), %xmm2 # x[col[j]]
    mulsd   %xmm1, %xmm2         # val[j] * x[col[j]]
    addsd   %xmm2, %xmm0         # acc += val[j] * x[col[j]]
    incq    %r9
    cmpq    %rdi, %r9
    jl      .loop_elems

    movsd   %xmm0, (%r11,%rax,8) # y[row] = acc
    jmp     .next_row

.row_empty:
    movq    $0, (%r11,%rax,8)    # y[row] = 0

.next_row:
    incq    %rax
    jmp     .loop_rows

.done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
