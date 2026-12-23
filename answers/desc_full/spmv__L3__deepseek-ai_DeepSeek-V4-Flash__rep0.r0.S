    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Arguments:
    #   rdi = nrows
    #   rsi = ncols
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   Stack: 8(%rbp) = y

    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                # align stack

    mov     %rdi, %r14              # nrows
    mov     %rsi, %r15              # ncols
    mov     %rdx, %r12              # rowptr
    mov     %rcx, %r13              # col
    mov     %r8, %rbx               # val
    mov     %r9, %r10               # x
    mov     16(%rbp), %r11          # y

    xor     %eax, %eax              # row index i = 0

.Lrow_loop:
    cmp     %r14, %rax              # if i >= nrows, done
    jae     .Ldone

    # Get start and end of this row in col/val arrays
    mov     (%r12,%rax,8), %r8      # start = rowptr[i]
    mov     8(%r12,%rax,8), %r9     # end   = rowptr[i+1]

    # Initialize row sum to 0.0
    xorpd   %xmm0, %xmm0

    # Process elements in this row (scalar loop, sufficient for correctness)
    cmp     %r8, %r9
    je      .Lrow_empty

.Lcol_loop:
    # Load column index
    mov     (%r13,%r8,8), %rcx      # col[j]
    # Load matrix value
    movsd   (%rbx,%r8,8), %xmm1     # val[j]
    # Load x[col[j]]
    movsd   (%r10,%rcx,8), %xmm2
    # Multiply and accumulate
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %r8
    cmp     %r9, %r8
    jl      .Lcol_loop

.Lrow_empty:
    # Store result to y[i]
    movsd   %xmm0, (%r11,%rax,8)

    inc     %rax
    jmp     .Lrow_loop

.Ldone:
    # Restore registers and return
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spmv, .-spmv
