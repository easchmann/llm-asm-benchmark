    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          # align stack to 16 bytes

    # Arguments:
    #   rdi = nrows
    #   rsi = ncols
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   y is at stack offset 64 from current rsp (8 + 6*8 + 8 = 64)

    movq    %rdi, %r12        # r12 = nrows
    movq    %rdx, %r13        # r13 = rowptr
    movq    %rcx, %r14        # r14 = col
    movq    %r8,  %r15        # r15 = val
    movq    %r9,  %rbx        # rbx = x
    movq    64(%rsp), %rbp    # rbp = y

    xorl    %r10d, %r10d      # r10 = row index i

.Lrow_loop:
    cmpq    %r12, %r10
    jge     .Ldone

    # Load row bounds
    movq    (%r13, %r10, 8), %r11    # r11 = rowptr[i]
    leaq    1(%r10), %rax
    movq    (%r13, %rax, 8), %rax    # rax = rowptr[i+1]
    cmpq    %rax, %r11
    je      .Lempty_row              # if rowptr[i] == rowptr[i+1] → empty

    # Initialize accumulator to 0 (using xmm0)
    xorpd   %xmm0, %xmm0

    # Main loop over nonzeros in this row
    movq    %r11, %rcx              # rcx = k = rowptr[i]
.Lnz_loop:
    cmpq    %rax, %rcx
    jge     .Lstore_result

    # Load column index and value
    movq    (%r14, %rcx, 8), %r9    # r9 = col[k]
    movsd   (%r15, %rcx, 8), %xmm1  # xmm1 = val[k]

    # Load x[col[k]] and multiply
    movsd   (%rbx, %r9, 8), %xmm2   # xmm2 = x[col[k]]
    mulsd   %xmm2, %xmm1            # xmm1 = val[k] * x[col[k]]
    addsd   %xmm1, %xmm0            # accumulate

    incq    %rcx
    jmp     .Lnz_loop

.Lstore_result:
    movsd   %xmm0, (%rbp, %r10, 8)  # y[i] = accumulator
    jmp     .Lnext_row

.Lempty_row:
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%rbp, %r10, 8)  # y[i] = 0

.Lnext_row:
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    # Epilogue: restore callee-saved registers
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size spmv, .-spmv
