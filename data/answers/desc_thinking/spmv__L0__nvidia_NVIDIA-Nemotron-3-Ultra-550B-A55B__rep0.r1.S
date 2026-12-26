.text
.globl spmv
.type spmv, @function
spmv:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13

    # Load arguments
    # RDI = nrows, RSI = ncols (unused), RDX = rowptr, RCX = col
    # R8  = val, R9 = x, Stack(40) = y (7th argument)
    movq    40(%rsp), %r10        # y
    movq    %rdi, %r11            # nrows -> r11 (loop counter)

    # Check for zero rows
    testq   %r11, %r11
    jle     .Lreturn

    xorq    %rax, %rax            # i = 0 (row index)

.Louter_loop:
    # Initialize accumulator for this row
    xorpd   %xmm0, %xmm0          # sum = 0.0

    # Load rowptr[i] and rowptr[i+1]
    movq    (%rdx, %rax, 8), %rbx     # row_start = rowptr[i]
    movq    8(%rdx, %rax, 8), %rbp    # row_end   = rowptr[i+1]

    # Check for empty row
    cmpq    %rbp, %rbx
    jge     .Lstore_result          # If empty, store 0.0

    # Inner loop (unrolled 2x)
    movq    %rbx, %r12              # k = row_start
    jmp     .Linner_check

.Linner_loop:
    # --- Iteration 1 ---
    movq    (%rcx, %r12, 8), %r13   # col[k]
    movsd   (%r8, %r12, 8), %xmm1   # val[k]
    movsd   (%r9, %r13, 8), %xmm2   # x[col[k]]
    mulsd   %xmm1, %xmm2            # val[k] * x[col[k]]
    addsd   %xmm2, %xmm0            # sum += ...
    incq    %r12                    # k++

    cmpq    %rbp, %r12
    jge     .Lstore_result          # Exit if done

    # --- Iteration 2 ---
    movq    (%rcx, %r12, 8), %r13
    movsd   (%r8, %r12, 8), %xmm1
    movsd   (%r9, %r13, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %r12

.Linner_check:
    cmpq    %rbp, %r12
    jl      .Linner_loop

.Lstore_result:
    # Store result y[i] = sum
    movsd   %xmm0, (%r10, %rax, 8)

    # Next row
    incq    %rax
    cmpq    %r11, %rax
    jl      .Louter_loop

.Lreturn:
    # Epilogue: restore callee-saved registers
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size spmv, .-spmv
