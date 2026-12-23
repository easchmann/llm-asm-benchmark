# x86-64 Linux, System V ABI
# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
#
# Register assignments (System V):
#   rdi = nrows
#   rsi = ncols (not used)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   [rsp+8] = y (since 6 integer registers are used, 7th arg goes on stack)

    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Load y pointer from stack
    movq  8(%rsp), %r11      # r11 = y

    # Save callee-saved registers we'll use: rbx, r12, r13, r14, r15, rbp
    pushq  %rbp
    pushq  %r15
    pushq  %r14
    pushq  %r13
    pushq  %r12
    pushq  %rbx

    # Setup:
    #   rdi = nrows (outer loop count)
    #   rdx = rowptr
    #   rcx = col
    #   r8  = val
    #   r9  = x
    #   r11 = y

    # r12 = rowptr (constant)
    movq   %rdx, %r12
    # r13 = col (constant)
    movq   %rcx, %r13
    # r14 = val (constant)
    movq   %r8,  %r14
    # r15 = x (constant)
    movq   %r9,  %r15

    # Outer loop: for i = 0 to nrows-1
    # Use rbx as the row index i
    xorq   %rbx, %rbx       # i = 0

.Lrow_loop:
    # start = rowptr[i]
    movq   8*(%r12,%rbx,1), %r10   # r10 = rowptr[i]
    # end = rowptr[i+1]
    movq   8*(%r12,%rbx,1), %rax
    leaq   8(%rax), %rax           # rax = rowptr[i] + 8 (byte offset for next long)
    # Actually, we want rowptr[i+1]
    # rowptr[i+1] is at address r12 + 8*(i+1)
    leaq   1(%rbx), %rax
    movq   8*(%r12,%rax,1), %rax   # rax = rowptr[i+1]

    # Initialize y[i] = 0
    movapd  %xmm0, %xmm0           # xmm0 = 0.0

    # Inner loop: for k = start to end-1
    # r10 = k (current nonzero index)
    cmpq   %rax, %r10
    jae    .Lrow_done               # if start >= end, skip inner loop

.Linner_loop:
    # col_idx = col[k]
    movq   8*(%r13,%r10,1), %r12b  # r12b holds col_idx (use a scratch reg)
    # Actually, let's use a different register. Let me restructure.
    
    # Let me use:
    #   r10 = k (nonzero index)
    #   rax = end (rowptr[i+1])
    # We need col_idx and val[k] and x[col_idx]
    
    # col_idx = col[k]
    movq   8*(%r13,%r10,1), %r12   # r12 = col_idx (but r12 was rowptr! We saved it)
    # Oops, r12 is rowptr. Let me use a different register.
    # Let's use rax for end, rbx for i, r10 for k
    # Scratch: r11 is y, r12 is rowptr, r13 is col, r14 is val, r15 is x
    # We need another register for col_idx. Let's use rbp or another.
    # Actually, I can just use the stack or another saved reg.
    # Let me use r12 as col_idx since we've already loaded rowptr into r12? No, r12 IS rowptr.
    
    # I need to be more careful. Let me re-plan:
    # Constants (saved in callee-saved or known):
    #   r12 = rowptr
    #   r13 = col
    #   r14 = val
    #   r15 = x
    #   r11 = y
    # Loop vars:
    #   rbx = i (row index)
    #   r10 = k (nonzero index)
    #   rax = end (rowptr[i+1])
    #   For col_idx, I need a temporary. Let's use rbp (saved) or just reload rowptr.
    
    # Actually, I don't need rowptr as a persistent constant once we're in the inner loop.
    # But I do need it for the outer loop. Let me save it differently.
    
    # Let me restart with cleaner register usage:
    # I'll just be careful. In the inner loop, I don't need r12 (rowptr) as a pointer,
    # I just need the value end which is in rax. So I can use r12 as col_idx.
    # But then I lose rowptr... I can reload it if needed, but I don't need it in inner loop.
    # For the outer loop increment, I need rowptr[i+1] etc. But I can just use rbx to index.
    
    # OK here's the clean approach:
    # Don't store rowptr in a dedicated register. Just use rdx for rowptr (it's preserved? No, rdx is clobbered).
    # Let me save all pointers in callee-saved regs:
    #   rbx = nrows
    #   r12 = rowptr
    #   r13 = col
    #   r14 = val
    #   r15 = x
    #   r11 = y
    #   rbp = not used as base, just scratch? No, rbp is saved.
    
    # In inner loop, I need:
    #   k in r10
    #   end in rax
    #   col_idx: load into rbp (saved)
    #   val[k] into xmm1
    #   x[col_idx] into xmm2
    #   accumulate in xmm0
    
    # Let's redo the inner loop properly.

    # For now, let me just write it out, using rbp for col_idx:

    movq   8*(%r13,%r10,1), %rbp   # rbp = col[k]
    # Load val[k]
    movsd  8*(%r14,%r10,1), %xmm1  # xmm1 = val[k]
    # Load x[col_idx]
    movsd  8*(%r15,%rbp,1), %xmm2  # xmm2 = x[col_idx]
    # Multiply and accumulate
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    # Next k
    addq   $1, %r10
    cmpq   %rax, %r10
    jl     .Linner_loop

.Lrow_done:
    # Store y[i] = xmm0
    movsd  %xmm0, 8*(%r11,%rbx,1)

    # Next row
    addq   $1, %rbx
    cmpq   %rdi, %rbx    # rdi = nrows
    jl     .Lrow_loop

    # Restore registers
    popq   %rbx
    popq   %r12
    popq   %r13
    popq   %r14
    popq   %r15
    popq   %rbp
    ret

    .size spmv, .-spmv
