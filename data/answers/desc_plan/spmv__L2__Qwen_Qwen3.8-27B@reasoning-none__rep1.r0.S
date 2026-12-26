    .text
    .globl spmv
    .p2align 4

    .cfi_startproc

spmv:
    # Arguments:
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # %rsp+8 = y

    # Save callee-saved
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

    # Move args to callee-saved
    movq    %rdi, %r12      # r12 = nrows
    movq    %rdx, %r13      # r13 = rowptr
    movq    %rcx, %r14      # r14 = col
    movq    %r8,  %r15      # r15 = val
    movq    %r9,  %rbx      # rbx = x
    # y is at 48(%rsp)

    # i = 0
    xorl    %r11d, %r11d

.L_outer_loop:
    cmpq    %r12, %r11
    jge     .L_done

    # Load row bounds
    movq    (%r13, %r11, 8), %r8     # r8 = rowptr[i]
    movq    8(%r13, %r11, 8), %r9    # r9 = rowptr[i+1]

    # Calculate count
    subq    %r8, %r9                  # r9 = count

    # Pointers to start of row data
    leaq    (%r14, %r8, 8), %r10     # r10 = &col[rowptr[i]]
    leaq    (%r15, %r8, 8), %r11?    # Conflict: r11 is i.
    # Use %rax for val pointer?
    # Let's use %r10 for col ptr, %rcx for val ptr.
    # r11 is i.
    leaq    (%r15, %r8, 8), %rcx     # rcx = &val[rowptr[i]]

    # Initialize sum to 0.0 in xmm0
    vpxor   %xmm0, %xmm0, %xmm0

    # Inner loop
    # r9 = count
    # r10 = &col[k]
    # rcx = &val[k]
    # rbx = x
    
.L_inner_loop:
    testq   %r9, %r9
    je      .L_store_y

    # Load col index
    movq    (%r10), %r8               # r8 = col[k] (clobber r8, which held start, no longer needed)
    
    # Load x[r8]
    movsd   (%rbx, %r8, 8), %xmm1     # xmm1 = x[col[k]]
    
    # Load val[k]
    movsd   (%rcx), %xmm2             # xmm2 = val[k]
    
    # Multiply
    vmulpd  %xmm1, %xmm2, %xmm2       # xmm2 = val * x
    
    # Add to sum
    vaddpd  %xmm2, %xmm0, %xmm0       # xmm0 += xmm2
    
    # Advance pointers and count
    addq    $8, %r10                  # r10 += 8
    addq    $8, %rcx                  # rcx += 8
    decq    %r9                       # count--
    
    jmp     .L_inner_loop

.L_store_y:
    # Store sum to y[i]
    # y is at 48(%rsp)
    # y[i] = 48(%rsp) + i*8
    movsd   %xmm0, 48(%rsp, %r11, 8)

    # Next row
    incq    %r11
    jmp     .L_outer_loop

.L_done:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    .cfi_adjust_cfa_offset -40

    ret
    .cfi_endproc

    .section .note.GNU-stack,"",@progbits
