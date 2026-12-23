    .text
    .globl spmv
    .type spmv, @function
    .p2align 4

spmv:
    # System V x86-64 calling convention:
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # Stack: y is at [rsp+8]

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Save caller-saved registers that we'll use
    pushq   %rax
    pushq   %rcx
    pushq   %r8

    # Load y from stack. After the pushes, we need to calculate the offset.
    # Initial stack layout at function entry:
    # [rsp+0] = return address
    # [rsp+8] = y
    #
    # We pushed rbp, r15, r14, r13, r12, rbx, rax, rcx, r8
    # That's 9 pushes = 72 bytes.
    # So y is now at [rsp + 72 + 8] = [rsp + 80]? 
    # Wait, let's think more carefully.
    # At entry: rsp points to return address. y is at [rsp+8].
    # push %rbp: rsp -= 8, [rsp] = old rbp. y is now at [rsp+16].
    # push %r15: rsp -= 8. y at [rsp+24].
    # push %r14: rsp -= 8. y at [rsp+32].
    # push %r13: rsp -= 8. y at [rsp+40].
    # push %r12: rsp -= 8. y at [rsp+48].
    # push %rbx: rsp -= 8. y at [rsp+56].
    # push %rax: rsp -= 8. y at [rsp+64].
    # push %rcx: rsp -= 8. y at [rsp+72].
    # push %r8:  rsp -= 8. y at [rsp+80].
    # So y is at [rsp+80].

    movq    80(%rsp), %r10   # r10 = y

    # Set up register aliases
    movq    %rdi, %r11       # r11 = nrows
    movq    %rdx, %r12       # r12 = rowptr
    movq    %rcx, %r13       # r13 = col
    movq    %r8,  %r14       # r14 = val
    movq    %r9,  %r15       # r15 = x

    # Loop over rows
    movq    $0, %rbx
.sp_row_loop:
    # Get rowptr[i] and rowptr[i+1]
    movq    (%r12, %rbx, 8), %r8      # r8 = rowptr[i]
    movq    8(%r12, %rbx, 8), %r9     # r9 = rowptr[i+1]

    # Initialize y[i] = 0.0
    xorpd   %xmm0, %xmm0

    # Loop over non-zeros in this row
.sp_inner_loop:
    cmpq    %r9, %r8
    je      .sp_inner_done

    # Load column index
    movq    (%r13, %r8, 8), %rax      # rax = col[k]

    # Load x[col[k]]
    movsd   (%r15, %rax, 8), %xmm1    # xmm1 = x[col[k]]

    # Load val[k]
    movsd   (%r14, %r8, 8), %xmm2     # xmm2 = val[k]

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

    # Epilogue: pop in reverse order
    popq    %r8
    popq    %rcx
    popq    %rax
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
