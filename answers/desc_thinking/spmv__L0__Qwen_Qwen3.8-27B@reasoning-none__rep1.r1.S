    .text
    .globl spmv
    .type spmv, @function

spmv:
    # System V: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, y at 8(%rsp)
    
    # Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Load y pointer: it was at 8(%rsp) on entry.
    # After push rbp, rsp decreased by 8.
    # After 5 more pushes, rsp decreased by 40 more.
    # Total decrease: 48. So y is at rbp+40 (since rbp = entry_rsp, and y was at entry_rsp+8, but wait...)
    # Let me recalculate: 
    # At function entry, y is at 8(%rsp).
    # After `pushq %rbp`, rsp = old_rsp - 8, and rbp = old_rsp.
    # So y is at rbp + 8.
    # Then we push 5 more registers, but rbp doesn't change.
    # So y is at rbp + 8.
    movq    8(%rbp), %r15    # r15 = y pointer
    
    # Set up base pointers
    movq    %rdx, %r12        # r12 = rowptr
    movq    %rcx, %r13        # r13 = col
    movq    %r8,  %r14        # r14 = val
    movq    %r9,  %rbx        # rbx = x
    movq    %rdi, %r10        # r10 = nrows (save it since we'll use rdi for something else? Actually rdi is caller-saved, but let's save it anyway)
    
    # Check nrows
    cmpq    $0, %r10
    jle     .Ldone
    
    # Outer loop: i = 0 to nrows-1
    xorq    %rax, %rax        # rax = i = 0
    
.Louter:
    cmpq    %r10, %rax
    jge     .Ldone
    
    # Load rowptr[i] and rowptr[i+1]
    leaq    (%r12,%rax,8), %r11      # r11 = &rowptr[i]
    movq    (%r11), %r8              # r8 = rowptr[i] (start)
    movq    8(%r11), %r9             # r9 = rowptr[i+1] (end)
    
    # s = 0.0
    xorpd   %xmm0, %xmm0
    
    # Inner loop: k from start to end-1
.Linner:
    cmpq    %r9, %r8
    jge     .Linner_done
    
    # idx = col[k]
    movq    (%r13,%r8,8), %r10       # r10 = col[k]
    
    # Load x[col[k]]
    movsd   (%rbx,%r10,8), %xmm1     # xmm1 = x[col[k]]
    
    # Load val[k]
    movsd   (%r14,%r8,8), %xmm2      # xmm2 = val[k]
    
    # s += val[k] * x[col[k]]
    mulsd   %xmm1, %xmm2             # xmm2 = val[k] * x[col[k]]
    addsd   %xmm2, %xmm0             # xmm0 += product
    
    incq    %r8
    jmp     .Linner
    
.Linner_done:
    # y[i] = s
    movsd   %xmm0, (%r15,%rax,8)
    
    incq    %rax
    jmp     .Louter
    
.Ldone:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spmv, .-spmv
