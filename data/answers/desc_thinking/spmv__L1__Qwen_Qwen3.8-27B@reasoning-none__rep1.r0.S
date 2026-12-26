    .section .text
    .globl spmv
    .type spmv, @function

spmv:
    # Parameters (System V AMD64 ABI):
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr (long*)
    # %rcx = col (long*)
    # %r8  = val (double*)
    # %r9  = x (double*)
    # %stack[0] = y (double*)

    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp          # space for local vars (alignment + saved pointer)
    movq    40(%rbp), %r11     # y pointer (7th argument on stack)

    # We need to iterate over rows.
    # Use a loop over i = 0 .. nrows-1

    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %eax, %eax         # i = 0
.Lrow_loop:
    # Compute start = rowptr[i], end = rowptr[i+1]
    leaq    0(%rdx,%rax,8), %r12   # &rowptr[i]
    movq    (%r12), %rbx           # start index
    movq    8(%r12), %rcx          # end index (clobber rcx which held col; we need to reload)
    
    # Wait, rcx was col. We need to save col pointer.
    # Let's use different registers.
    # Re-plan register usage:
    # %rdi = nrows (clobbered in loop? no, we can keep it)
    # Actually, let's use:
    # %rdi = nrows
    # %r14 = rowptr
    # %r15 = col
    # %r12 = val
    # %r13 = x
    # %r11 = y
    # %r10 = y[i] pointer

    # Let me restructure with clearer register allocation.

.Lstart:
    movq    %rdi, %r14         # r14 = nrows
    movq    %rsi, %r15         # r15 = ncols (not really needed directly)
    movq    %rdx, %r12         # r12 = rowptr
    movq    %rcx, %r13         # r13 = col
    movq    %r8,  %r11         # r11 = val
    movq    %r9,  %r10         # r10 = x
    movq    40(%rbp), %r14     # Hmm, conflict. Let me redo.

    # Let me carefully set up registers at the start.
.Lsetup:
    movq    %rdi, %r8          # r8  = nrows
    movq    %rsi, %r9          # r9  = ncols
    movq    %rdx, %r10         # r10 = rowptr
    movq    %rcx, %r11         # r11 = col
    movq    %r8,  %r12         # Wait, r8 is already nrows. Let me use different regs.
    
    # OK final register plan:
    # %rax = loop counter i
    # %r8  = nrows
    # %r9  = rowptr
    # %r10 = col
    # %r11 = val
    # %r12 = x
    # %r13 = y
    # %r14 = start index for current row
    # %r15 = end index for current row
    # %rbx = k (inner loop counter)
    # %xmm0 or accumulators for sum

.Lsetup2:
    movq    %rdi, %r8          # nrows
    movq    %rdx, %r9          # rowptr
    movq    %rcx, %r10         # col
    movq    %r8,  %r11         # val -- WAIT, r8 is now nrows!

    # Ugh, the 5th arg is in r8. Let me just save everything to stack or use very careful ordering.

    # Let me restart with a cleaner approach. I'll save all args to locals.

.Lsave_args:
    movq    %rdi, -8(%rbp)     # nrows
    movq    %rsi, -16(%rbp)    # ncols
    movq    %rdx, -24(%rbp)    # rowptr
    movq    %rcx, -32(%rbp)    # col
    movq    %r8,  -40(%rbp)    # val
    movq    %r9,  -48(%rbp)    # x
    movq    40(%rbp), -56(%rbp) # y (from stack arg)

    # Now load into working registers:
    movq    -8(%rbp), %r8      # r8 = nrows
    movq    -24(%rbp), %r9     # r9 = rowptr
    movq    -32(%rbp), %r10    # r10 = col
    movq    -40(%rbp), %r11    # r11 = val
    movq    -48(%rbp), %r12    # r12 = x
    movq    -56(%rbp), %r13    # r13 = y

    testq   %r8, %r8
    jle     .Ldone

    xorl    %eax, %eax         # i = 0

.Louter:
    # i is in %eax
    # rowptr[i] and rowptr[i+1]
    leaq    0(%r9,%rax,8), %rcx  # &rowptr[i]
    movq    (%rcx), %r14         # start
    movq    8(%rcx), %r15        # end

    # y[i] = 0
    leaq    0(%r13,%rax,8), %rdx  # &y[i]
    movl    $0, %esi
    movsd   (%rdx), %xmm0         # Hmm, y[i] is output, initial contents undefined. We need to set it to 0 first.
    # Actually we can just set y[i] = 0.0 by storing zero.
    xorps   %xmm0, %xmm0
    movsd   %xmm0, (%rdx)

    # Now if start == end, skip inner loop
    cmpq    %r14, %r15
    je      .Lnext_row

    movq    %r14, %rbx           # k = start

.Linner:
    # load col[k] and val[k]
    leaq    0(%r10,%rbx,8), %rcx  # &col[k]
    movq    (%rcx), %rcx           # col[k]
    leaq    0(%r11,%rbx,8), %rdx  # &val[k]
    movsd   (%rdx), %xmm1           # val[k]
    
    # x[col[k]]
    movsd   0(%r12,%rcx,8), %xmm2   # x[col[k]]
    
    # multiply and accumulate
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    incq    %rbx
    cmpq    %r15, %rbx
    jl      .Linner

    # store y[i]
    leaq    0(%r13,%rax,8), %rdx
    movsd   %xmm0, (%rdx)

.Lnext_row:
    incq    %rax
    cmpq    %r8, %rax
    jl      .Louter

.Ldone:
    leave
    ret

    .size spmv, .-spmv
