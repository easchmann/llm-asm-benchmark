# x86-64 Linux, System V calling convention
# void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
#
# Arguments:
#   %rdi = nrows
#   %rsi = ncols
#   %rdx = rowptr
#   %rcx = col
#   %r8  = val
#   %r9  = x
#   %r10 = y (via stack? No, System V: 7th arg is on stack)
#
# Wait, let me recount the arguments for spmv:
#   1: long nrows          -> %rdi
#   2: long ncols          -> %rsi
#   3: const long *rowptr  -> %rdx
#   4: const long *col     -> %rcx
#   5: const double *val   -> %r8
#   6: const double *x     -> %r9
#   7: double *y           -> [rsp+8] (stack, since it's the 7th argument)

    .text
    .globl spmv
    .type spmv, @function

spmv:
    # Save callee-saved registers we might clobber
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    
    # Load y pointer from stack
    # At function entry, [rsp+8] was the 7th arg after prologue pushed rbp
    # Wait, we pushed rbp first, then others. Let me be careful.
    
    # Let me redo the prologue more carefully.
    # We need to save y which is at [old_rsp+8]
    
    # Let's restart with a cleaner approach:
    # On entry:
    #   %rdi = nrows
    #   %rsi = ncols  
    #   %rdx = rowptr
    #   %rcx = col
    #   %r8  = val
    #   %r9  = x
    #   [rsp+8] = y
    
    # We'll use the following register assignments:
    #   %rbx = nrows
    #   %r12 = ncols
    #   %r13 = rowptr
    #   %r14 = col
    #   %r15 = val
    #   %r10 = x
    #   %r11 = y
    #   %r12 will be reused for loop counter or similar
    
    # Actually let me use a different plan:
    #   %rbx  = nrows (loop bound for rows)
    #   %r13  = rowptr
    #   %r14  = col
    #   %r15  = val
    #   %r10  = x
    #   %r11  = y
    #   %rcx  = col (keep, but we'll reload as needed)
    #   %r8   = val (keep)
    #   %r9   = x (keep)
    
    # Let me be very explicit:
    
    # At this point in the above attempt, I already did pushes. Let me scrap and redo.

    # OK, starting fresh in my head. Here's the actual code:

    # First, let me properly handle the prologue.
    # I'll just write the correct code now.

    # (The above pushes have been done, but let me think about what's on the stack)
    # After:
    #   pushq %rbp    -> [rsp] = old rbp, rsp decremented by 8
    #   pushq %rbx    -> [rsp] = old rbx
    #   pushq %r12    -> [rsp] = old r12
    #   pushq %r13    -> [rsp] = old r13
    #   pushq %r14    -> [rsp] = old r14
    #   pushq %r15    -> [rsp] = old r15
    #   pushq %r10    -> [rsp] = old r10
    # So y was at original [rsp+8]. After 7 pushes, original [rsp+8] is now at [rsp + 8*7 + 8] = [rsp + 64]
    # Wait, let me think again. Originally, y is at [rsp+8] (assuming 16-byte aligned stack, but the caller may have passed it).
    # Actually, in System V ABI, the 7th argument is at [rsp+8] on function entry (since rsp points to the return address... no wait).
    # 
    # In System V ABI for x86-64, arguments are passed in registers for the first 6, and the 7th and beyond are on the stack.
    # The stack layout at function entry:
    #   [rsp]     = return address
    #   [rsp+8]   = 7th argument (y)
    #   [rsp+16]  = 8th argument (if any)
    # etc.
    #
    # So y is at [rsp+8] at function entry.
    #
    # After my 7 pushes (rbp, rbx, r12, r13, r14, r15, r10), the stack pointer has moved down by 56 bytes.
    # So the original [rsp+8] is now at [rsp + 56 + 8] = [rsp + 64].
    
    # Load y
    movq    64(%rsp), %r11      # y
    
    # Now set up our working registers
    movq    %rdi, %rbx          # nrows
    movq    %rdx, %r13          # rowptr
    movq    %rcx, %r14          # col
    movq    %r8,  %r15          # val
    movq    %r9,  %r10          # x
    
    # Main loop: for i = 0 to nrows-1
    #   sum = 0.0
    #   for j = rowptr[i] to rowptr[i+1]-1:
    #       sum += val[j] * x[col[j]]
    #   y[i] = sum
    
    xorl    %eax, %eax          # i = 0 (use %eax as loop counter, zero-extend to %rax)
    
    .Lrow_loop:
    cmpq    %rbx, %rax
    jge     .Lrow_done
    
    # Load rowptr[i] and rowptr[i+1]
    movq    (%r13,%rax,8), %rcx    # start = rowptr[i]
    movq    8(%r13,%rax,8), %rdx   # end = rowptr[i+1]
    
    # Initialize accumulator
    xorpd   %xmm0, %xmm0          # sum = 0.0 (as double)
    
    # Inner loop: for j = start to end-1
    #   sum += val[j] * x[col[j]]
    
    # If start == end, skip inner loop (empty row)
    cmpq    %rdx, %rcx
    je      .Linner_done
    
    .Linner_loop:
    # Load column index
    movq    (%r14,%rcx,8), %r8      # col[j] -> use %r8 temporarily
    
    # Load val[j]
    movsd   (%r15,%rcx,8), %xmm1     # val[j]
    
    # Load x[col[j]]
    movsd   (%r10,%r8,8), %xmm2      # x[col[j]]
    
    # sum += val[j] * x[col[j]]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    # Increment j
    incq    %rcx
    
    # Check if j < end
    cmpq    %rdx, %rcx
    jl      .Linner_loop
    
    .Linner_done:
    # Store y[i] = sum
    movsd   %xmm0, (%r11,%rax,8)
    
    # Increment i
    incq    %rax
    jmp     .Lrow_loop
    
    .Lrow_done:
    # Epilogue
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spmv, .-spmv
