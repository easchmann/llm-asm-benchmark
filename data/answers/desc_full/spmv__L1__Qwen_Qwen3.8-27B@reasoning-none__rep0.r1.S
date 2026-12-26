    .text
    .globl spmv
    .type spmv, @function
spmv:
    # System V AMD64 calling convention:
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # 7th arg on stack at [rsp] = y

    # Save callee-saved registers and set up stack frame
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %r10
    push   %r11

    # Set up registers
    mov    %rdi, %r12         # r12 = nrows
    mov    %rdx, %r14         # r14 = rowptr
    mov    %rcx, %r15         # r15 = col
    mov    %r8,  %r13         # r13 = val
    mov    %r9,  %rbx         # rbx = x
    mov    64(%rsp), %r11     # r11 = y (7 pushes = 56 bytes, but rbp was pushed first so offset is 56+8=64)

    # Actually let me recalculate:
    # After 7 pushes, rsp has decreased by 56 bytes
    # The 7th argument (y) is at original rsp + 8
    # So it's at current rsp + 56 + 8 = current rsp + 64

    # Row loop
    xor    %r10d, %r10d       # r10 = i (row index)

.Lrow_loop:
    cmp    %r12, %r10
    jge    .Lfinish

    # start = rowptr[i], end = rowptr[i+1]
    mov    (%r14, %r10, 8), %r8        # r8 = start
    mov    8(%r14, %r10, 8), %r9       # r9 = end

    # Check empty row
    cmp    %r9, %r8
    je     .Lstore_zero

    # Initialize accumulator
    xorps  %xmm0, %xmm0

    # k = start
    mov    %r8, %rsi             # rsi = k

.Linner_loop:
    cmp    %r9, %rsi
    jge    .Linner_done

    # c = col[k]
    mov    (%r15, %rsi, 8), %rax      # rax = col[k]

    # xmm1 = x[c]
    movsd  (%rbx, %rax, 8), %xmm1

    # xmm2 = val[k]
    movsd  (%r13, %rsi, 8), %xmm2

    # xmm2 = xmm2 * xmm1
    mulsd  %xmm1, %xmm2

    # xmm0 += xmm2
    addsd  %xmm2, %xmm0

    inc    %rsi
    jmp    .Linner_loop

.Linner_done:
    # y[i] = xmm0
    movsd  %xmm0, (%r11, %r10, 8)
    jmp    .Lnext_row

.Lstore_zero:
    # y[i] = 0.0
    xorps  %xmm0, %xmm0
    movsd  %xmm0, (%r11, %r10, 8)

.Lnext_row:
    inc    %r10
    jmp    .Lrow_loop

.Lfinish:
    pop    %r11
    pop    %r10
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size spmv, .-spmv
