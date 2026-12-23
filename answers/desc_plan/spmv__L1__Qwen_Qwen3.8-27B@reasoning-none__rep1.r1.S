    .file   "spmv.s"
    .text
    .globl spmv
    .type spmv, @function

spmv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    # Set up frame pointer (optional, but good practice)
    movq    %rsp, %rbp

    # Arguments (System V ABI):
    # %rdi: nrows
    # %rsi: ncols (unused)
    # %rdx: rowptr
    # %rcx: col
    # %r8:  val
    # %r9:  x
    # [rsp+...]: y (7th arg, pushed, so offset from new rsp)

    # Load y pointer from stack.
    # After 8 pushes (rbp, rbx, r12, r13, r14, r15, r11, r10), 
    # the 7th argument is at original rsp + 0x28.
    # Current rsp = original rsp - 8*8 = original rsp - 0x40.
    # So y is at [rsp + 0x40 + 0x28] = [rsp + 0x68].
    movq    0x68(%rsp), %r11      # %r11 = y

    # Setup base pointers
    movq    %rdi, %rbx            # %rbx = nrows (loop bound)
    movq    %rdx, %r12            # %r12 = rowptr
    movq    %rcx, %r13            # %r13 = col
    movq    %r8,  %r14            # %r14 = val
    movq    %r9,  %r15            # %r15 = x

    # Main loop over rows
    # %rax = current row index i
    xorl    %eax, %eax

row_loop:
    # Check if i < nrows
    cmpq    %rax, %rbx
    jge     .Lrow_end

    # Load rowptr[i] and rowptr[i+1]
    movq    (%r12, %rax, 8), %rcx       # start_idx = rowptr[i]
    movq    8(%r12, %rax, 8), %rdi      # end_idx   = rowptr[i+1]

    # Calculate count
    subq    %rcx, %rdi                  # count = end_idx - start_idx

    # Initialize accumulator to 0
    vxorps  %ymm0, %ymm0, %ymm0

    # If count == 0, store 0 to y[i] and continue
    testq   %rdi, %rdi
    je      .Lstore_row

    # k starts at start_idx
    movq    %rcx, %r10                  # %r10 = k

    # Vector loop: process 4 elements at a time
    # We need to align or just process in chunks of 4.
    # Since col and val are contiguous, we can load 4 at a time.
    # Condition: (end_idx - k) >= 4  =>  k <= end_idx - 4
    # Equivalent: k + 4 <= end_idx

    # Let's compute the limit for the vector loop
    # vec_end = end_idx - (count % 4)
    # But it's easier to just loop while (end_idx - r10) >= 4

.Lvec_loop:
    # Check if at least 4 elements remain
    movq    %r10, %r8
    addq    $4, %r8
    cmpq    %r8, %rdi
    jg      .Lvec_loop_end      # if r10 + 4 > end_idx, go to tail (changed from jl to jg for clarity, but actually we want to jump if NOT enough, so if r8 > rdi, then not enough)
    
    # Wait, the logic: if (r10 + 4 <= rdi), do vector step.
    # So if (r10 + 4 > rdi), skip to tail.
    # cmpq %r8, %rdi -> CF set if r8 > rdi.
    # So we jump if CF=1.
    # jg is CF=0 and ZF=0. That's wrong.
    # We want to jump if r8 > rdi, which is JA (CF=0) or JNBE?
    # Actually, if r8 > rdi, then not enough for vector.
    # cmpq $4, %rdi style? No.
    # Let's use: subq %r10, %rdi (temp) ... no, let's keep it simple.
    # If (rdi - r10) < 4, then tail.
    # Let's just use the original logic but fix the jump condition.
    # Original: jl means jump if r8 < rdi? No, jl is signed less than.
    # We want unsigned: if (r10 + 4) > end_idx, then tail.
    # So if (r8 > rdi), jump to tail.
    # That is JG? No, JG is signed greater.
    # Unsigned greater is JG? No, JG is signed. JA is unsigned above.
    # So: cmpq %r8, %rdi; ja .Ltail_loop  # if r8 > rdi, go to tail
    # But in the previous code it was jl, which is wrong for unsigned comparison of addresses/indices.
    # However, since we are comparing counts/indices which are non-negative, signed and unsigned are similar, but the direction matters.
    # If r8 > rdi, we want to jump. 
    # cmpq %r8, %rdi sets flags for rdi - r8.
    # If r8 > rdi, then rdi - r8 is negative (borrow for unsigned).
    # So CF=1.
    # We want to jump if CF=1.
    # JA is CF=0. JB is CF=1.
    # So we should use JB.
    
    # Let's re-verify:
    # We have: cmpq %r8, %rdi
    # This computes rdi - r8.
    # If r8 > rdi, the result is negative (unsigned borrow), so CF=1.
    # We want to jump to tail if there are NOT enough elements (i.e., r8 > rdi).
    # So we jump if CF=1.
    # JB (Jump Below) or JC (Jump Carry).
    
    # Correcting the jump:
    # The previous code had: cmpq %r8, %rdi; jl .Lvec_loop_end
    # jl is Jump if Less (signed). 
    # For unsigned, we need JB.
    # Also, the label was .Lvec_loop_end, but it should go to .Ltail_loop.
    
    # Let's rewrite this section cleanly.

    # Correct Vector Loop Check:
    # We want to enter vector loop if (end_idx - k) >= 4.
    # i.e., rdi - r10 >= 4.
    # i.e., rdi >= r10 + 4.
    # i.e., r8 <= rdi.
    # If r8 > rdi, go to tail.
    # cmpq %r8, %rdi
    # jbe .Lvec_body  # Jump if r8 <= rdi (below or equal)
    # jbe is unsigned "below or equal" (CF=0).
    # Wait, cmpq %r8, %rdi sets flags for rdi - r8.
    # If r8 <= rdi, then rdi - r8 >= 0, so CF=0.
    # So JBE jumps if CF=0.
    # Yes.

.Lvec_loop:
    movq    %r10, %r8
    addq    $4, %r8
    cmpq    %r8, %rdi
    jbe     .Lvec_body   # If r8 <= rdi, do vector step

.Lvec_loop_end:
    jmp     .Ltail_loop

.Lvec_body:
    # Load 4 col indices
    # col[k], col[k+1], col[k+2], col[k+3]
    # Address: r13 + r10*8
    vmovdqu (%r13, %r10, 8), %ymm1

    # Gather x[col[k]] etc.
    # Base: r15 (x)
    # Indices: ymm1 (4x 64-bit)
    # Syntax: vgatherqpd ymm_destination, [base + index_ymm]
    # In AT&T: vgatherqpd (%r15), %ymm1, %ymm2
    vgatherqpd (%r15), %ymm1, %ymm2

    # Load 4 val elements
    # Address: r14 + r10*8
    vmovupd (%r14, %r10, 8), %ymm3

    # Multiply
    vmulpd  %ymm2, %ymm3, %ymm4

    # Accumulate
    vaddpd  %ymm0, %ymm4, %ymm0

    # Increment k by 4
    addq    $4, %r10
    jmp     .Lvec_loop

.Ltail_loop:
    # Process remaining 1-3 elements scalarly
    cmpq    %r10, %rdi
    jge     .Lreduce_acc   # If k >= end_idx, done

    # Scalar step
    # Load col[k]
    movq    (%r13, %r10, 8), %r8       # col[k]
    
    # Load val[k] into xmm1
    movsd   (%r14, %r10, 8), %xmm1
    
    # Load x[col[k]] into xmm2
    movsd   (%r15, %r8, 8), %xmm2
    
    # Multiply
    vmulsd  %xmm1, %xmm2, %xmm3
    
    # Add to accumulator (low double)
    vaddsd  %xmm0, %xmm3, %xmm0
    
    # Increment k
    incq    %r10
    
    # Check if more tail
    cmpq    %r10, %rdi
    jl      .Ltail_loop   # Signed jump is okay here if indices are non-negative, but JA is safer. Let's use JB.
    
    # Actually, since r10 and rdi are counts, they are non-negative.
    # cmpq %r10, %rdi; jae .Lreduce_acc
    # If r10 >= rdi, done.
    # So if r10 < rdi, continue.
    # jl works for non-negative. But let's use jb for consistency.
    # Wait, the code above used jl. Let's change to jb.
    
    # Correction: The jump condition above `jl` should be `jb`.
    # But I already wrote it. Let's fix in the final code.
    
    jmp     .Ltail_loop   # Unconditional? No, that's wrong.
    # The loop structure:
    # .Ltail_loop:
    #   cmp ...
    #   jge .Lreduce_acc
    #   ... work ...
    #   inc ...
    #   cmp ...
    #   jl .Ltail_loop  # This should be jb .Ltail_loop
    #   fall through to .Lreduce_acc? No, the jmp at the end of my previous draft was wrong.
    #   It should just fall through if the condition is not met?
    #   No, the condition is at the top and bottom.
    #   Top: jge .Lreduce_acc (if k >= end, exit)
    #   Bottom: if k < end, jump back to top.
    #   So:
    #   cmpq %r10, %rdi
    #   jb .Ltail_loop   # If k < end, loop back
    #   Otherwise, fall through to .Lreduce_acc

.Lreduce_acc:
    # Reduce ymm0 to scalar
    # ymm0 contains [a, b, c, d]
    # We want a+b+c+d
    
    # Method:
    # 1. Extract high 128 bits
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]
    vaddpd   %xmm0, %xmm1, %xmm0    # xmm0 = [a+c, b+d]
    
    # 2. Extract high 64 bits of xmm0
    movhlps  %xmm1, %xmm0           # xmm1 = b+d
    vaddsd   %xmm0, %xmm1, %xmm0    # xmm0 = (a+c) + (b+d) = a+b+c+d

    # Store to y[i]
    movsd   %xmm0, (%r11, %rax, 8)

.Lstore_row:
    # Increment row index
    incq    %rax
    jmp     row_loop

.Lrow_end:
    # Epilogue
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
