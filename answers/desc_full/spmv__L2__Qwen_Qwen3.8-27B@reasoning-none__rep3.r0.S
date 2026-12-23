    .text
    .globl spmv
    .type spmv, @function
    .p2align 4

spmv:
    # Arguments (System V x86-64):
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # Stack: [rsp+8] = y (double *)

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    movq    56(%rbp), %r10    # y

    # Load nrows
    movq    %rdi, %r11        # r11 = nrows
    movq    %rdx, %r12        # r12 = rowptr
    movq    %rcx, %r13        # r13 = col
    movq    %r8, %r14         # r14 = val
    movq    %r9, %r15         # r15 = x

    # Loop over rows
    movq    $0, %rbx
.sp_row_loop:
    # Get rowptr[i] and rowptr[i+1]
    movq    (%r12, %rbx, 8), %r8      # rowptr[i]
    movq    8(%r12, %rbx, 8), %r9     # rowptr[i+1]

    # Initialize y[i] = 0.0
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r10, %rbx, 8)

    # Loop over non-zeros in this row
    # r8 = start index, r9 = end index
.sp_inner_loop:
    cmpq    %r9, %r8
    je      .sp_inner_done

    # Load column index
    movq    (%r13, %r8, 8), %rax      # col[k]

    # Load x[col[k]]
    movsd   (%r15, %rax, 8), %xmm1    # x[col[k]]

    # Load val[k]
    movsd   (%r14, %r8, 8), %xmm2     # val[k]

    # Multiply
    mulsd   %xmm1, %xmm2              # xmm2 = val[k] * x[col[k]]

    # Add to y[i]
    addsd   %xmm2, %xmm0              # xmm0 += val[k] * x[col[k]]

    # Increment r8
    incq    %r8
    jmp     .sp_inner_loop

.sp_inner_done:
    # Store y[i]
    movsd   %xmm0, (%r10, %rbx, 8)

    # Next row
    incq    %rbx
    cmpq    %r11, %rbx
    jl      .sp_row_loop

    # Epilogue
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
