    .text
    .globl spmv
    .p2align 4

    .cfi_startproc

spmv:
    # Arguments (System V AMD64 ABI):
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr (const long*)
    # %rcx = col (const long*)
    # %r8  = val (const double*)
    # %r9  = x (const double*)
    # %rsp + 8 = y (double*)

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    .cfi_adjust_cfa_offset 40
    .cfi_offset %rbx, -8
    .cfi_offset %r12, -16
    .cfi_offset %r13, -24
    .cfi_offset %r14, -32
    .cfi_offset %r15, -40

    # Move arguments to callee-saved registers
    movq    %rdi, %r12      # r12 = nrows
    movq    %rdx, %r13      # r13 = rowptr
    movq    %rcx, %r14      # r14 = col
    movq    %r8,  %r15      # r15 = val
    movq    %r9,  %rbx      # rbx = x
    # y is at 48(%rsp) (original %rsp+8, plus 40 bytes of pushed registers)

    # Initialize row index i = 0
    xorl    %r11d, %r11d

.L_outer_loop:
    # Check if i < nrows
    cmpq    %r12, %r11
    jge     .L_done

    # Load row bounds: start = rowptr[i], end = rowptr[i+1]
    movq    (%r13, %r11, 8), %r8     # r8 = rowptr[i]
    movq    8(%r13, %r11, 8), %r9    # r9 = rowptr[i+1]

    # Calculate count = end - start
    subq    %r8, %r9                  # r9 = count

    # Calculate pointers to the start of this row's data
    # r10 = pointer to col[start]
    # rcx = pointer to val[start]
    leaq    (%r14, %r8, 8), %r10     # r10 = col + start * 8
    leaq    (%r15, %r8, 8), %rcx     # rcx = val + start * 8

    # Initialize sum to 0.0
    vpxor   %xmm0, %xmm0, %xmm0

    # Inner loop: iterate over non-zero elements in this row
.L_inner_loop:
    testq   %r9, %r9
    je      .L_store_y

    # Load column index
    movq    (%r10), %r8               # r8 = col[k]

    # Load x[col[k]]
    movsd   (%rbx, %r8, 8), %xmm1     # xmm1 = x[col[k]]

    # Load val[k]
    movsd   (%rcx), %xmm2             # xmm2 = val[k]

    # Multiply val * x
    vmulpd  %xmm1, %xmm2, %xmm2       # xmm2 = val * x

    # Add to running sum
    vaddpd  %xmm2, %xmm0, %xmm0       # xmm0 += val * x

    # Advance pointers and decrement count
    addq    $8, %r10                  # r10 += 8
    addq    $8, %rcx                  # rcx += 8
    decq    %r9                       # count--

    jmp     .L_inner_loop

.L_store_y:
    # Store the sum to y[i]
    # y is at 48(%rsp), so y[i] is at 48(%rsp) + i*8
    movsd   %xmm0, 48(%rsp, %r11, 8)

    # Increment row index
    incq    %r11
    jmp     .L_outer_loop

.L_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    .cfi_adjust_cfa_offset -40

    ret
    .cfi_endproc

    .section .note.GNU-stack,"",@progbits
