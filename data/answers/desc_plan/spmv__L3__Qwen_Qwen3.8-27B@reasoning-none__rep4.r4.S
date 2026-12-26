	.text
	.globl spmv
	.type spmv, @function

spmv:
    # System V ABI x86-64 calling convention
    # %rdi = nrows
    # %rsi = ncols (unused, valid indices assumed)
    # %rdx = rowptr
    # %rcx = col
    # %r8   = val
    # %r9   = x
    # Stack +0x28 = y (after red zone consideration, but we manage our own frame)
    
    # Prologue
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack Layout (top to bottom):
    # [RBP+0]  old RBP
    # [RBP-8]  RBX
    # [RBP-16] R12
    # [RBP-24] R13
    # [RBP-32] R14
    # [RBP-40] R15
    # [RSP+0]  ... 
    # The 6th argument (y) is on the stack.
    # Before our pushes, RSP was aligned to 16 (assumed).
    # Args: RDI, RSI, RDX, RCX, R8, R9
    # 1st-5th args in registers.
    # 6th arg (y) is at [RSP+8] relative to entry RSP? 
    # Wait, let's trace carefully.
    # Entry: RSP points to 6th arg? No.
    # In System V, if there are <= 6 integer args, they go in RDI, RSI, RDX, RCX, R8, R9.
    # The 6th arg is in R9? No.
    # 1: RDI
    # 2: RSI
    # 3: RDX
    # 4: RCX
    # 5: R8
    # 6: R9
    # Wait, is y the 6th arg?
    # void spmv(long nrows, long ncols, const long *rowptr, const long *col, const double *val, const double *x, double *y)
    # 1. nrows
    # 2. ncols
    # 3. rowptr
    # 4. col
    # 5. val
    # 6. x
    # 7. y
    # So y is the 7th argument!
    # Therefore, y is on the stack.
    # At function entry, RSP points to the 7th argument (y).
    # Let's verify:
    # RDI: nrows
    # RSI: ncols
    # RDX: rowptr
    # RCX: col
    # R8: val
    # R9: x
    # [RSP+0]: y
    # [RSP+8]: return address (handled by CALL)
    
    # So, y is at [RSP+0] at entry.
    
    # Let's save the arguments to callee-saved registers to avoid clobbering.
    # R12 <- rowptr (RDX)
    # R13 <- col (RCX)
    # R14 <- val (R8)
    # R15 <- x (R9)
    # RBX <- y ([RSP+0] at entry, which is now [RBP+16]?)
    
    # Let's calculate the offset to y.
    # Entry RSP = S
    # push RBP -> RSP = S-8, RBP = S-8
    # push RBX -> RSP = S-16
    # push R12 -> RSP = S-24
    # push R13 -> RSP = S-32
    # push R14 -> RSP = S-40
    # push R15 -> RSP = S-48
    
    # We need to load y from the stack.
    # At entry, y was at [S].
    # Current RSP is S-48.
    # So y is at [RSP + 48].
    
    movq  (%rsp), %rbx       # rbx = y (This is WRONG because we already pushed)
    
    # Let's do this more carefully.
    # I will use local variables on the stack or just move them before pushing?
    # No, standard practice:
    
    # Let's restart the prologue logic in the code.
    
    # Current state in previous attempt:
    # I pushed 6 registers.
    # Then I tried to load y from 96(%rsp).
    # Let's re-verify.
    
    # Entry RSP = S.
    # y is at [S].
    #
    # pushq %rbp  -> RSP = S-8. [S-8] = RBP. RBP = S-8.
    # movq  %rsp, %rbp
    # pushq %rbx  -> RSP = S-16
    # pushq %r12  -> RSP = S-24
    # pushq %r13  -> RSP = S-32
    # pushq %r14  -> RSP = S-40
    # pushq %r15  -> RSP = S-48
    #
    # We need to access the original stack location S.
    # Current RSP = S-48.
    # S = RSP + 48.
    # y is at [S].
    # So y is at 48(%rsp).
    
    # In my previous code, I used 96(%rsp). That was the bug.
    # Why did I think 96?
    # I probably thought the return address was involved or miscounted.
    # [RSP] at entry is the 7th arg.
    
    # Also, the feedback said "x: input was modified".
    # I used %xmm0-%xmm3. I didn't touch x memory directly except reading.
    # Did I write to x?
    # movsd (%r15, %r8, 8), %xmm2  <- Read x.
    # No writes to x.
    # Why would x be modified?
    # Maybe stack corruption?
    # If I read from wrong stack offset, I might read garbage as y pointer and write to arbitrary memory?
    # Or if y pointer was wrong, I wrote y values to wrong place.
    # If y was interpreted as something else...
    # If 96(%rsp) was read as y, and 96(%rsp) contained the return address or something else,
    # then movsd %xmm0, (%rbx, %rax, 8) would write to memory pointed by garbage.
    # This could corrupt x, rowptr, etc.
    
    # Let's fix the offset to 48(%rsp).
    
    # Let's rewrite the whole thing cleanly.

spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    # R12 = rowptr (RDX)
    # R13 = col (RCX)
    # R14 = val (R8)
    # R15 = x (R9)
    # RBX = y (from stack)
    # RAX = nrows (RDI) - use RAX for counter? RDI is volatile, let's keep nrows in R11? 
    # No, let's just use RDI for nrows since it's volatile and we don't need it preserved.
    # But RDI is used for args. We are past arg passing.
    # Let's use R10 or R11 for loop counters if needed, or RAX.
    # RAX is volatile. We can use it.
    
    movq    %rdx, %r12      # rowptr
    movq    %rcx, %r13      # col
    movq    %r8,  %r14      # val
    movq    %r9,  %r15      # x
    movq    48(%rsp), %rbx  # y  (Offset calculation: 6 pushes * 8 = 48)
    movq    %rdi, %r11      # nrows in R11 (volatile, but fine) or use RAX
    # Let's use RAX for row index i.
    # We need nrows for comparison. Let's put it in R10.
    movq    %rdi, %r10      # nrows in R10

    xorq    %rax, %rax      # i = 0

.row_loop:
    cmpq    %r10, %rax
    jge     .done

    # i = RAX
    # Load rowptr[i] and rowptr[i+1]
    # Address of rowptr[i] = R12 + RAX * 8
    movq    (%r12, %rax, 8), %rdx   # rdx = start
    movq    8(%r12, %rax, 8), %rcx  # rcx = end

    # Initialize accumulator
    xorpd   %xmm0, %xmm0

    # If start == end, row is empty
    cmpq    %rdx, %rcx
    je      .store_y

    # Inner loop
    # j goes from start to end-1
    # We use RSI for j? RSI is volatile.
    # Let's use R11? R11 has nrows. 
    # Let's use R12? No, R12 is rowptr.
    # Let's use R13? No, R13 is col.
    # Let's use R14? No, R14 is val.
    # Let's use R15? No, R15 is x.
    # Let's use RBX? No, RBX is y.
    # Let's use R8? Volatile.
    # Let's use R9? Volatile.
    # Let's use R11? It holds nrows. We can move nrows to stack or use another reg.
    # Actually, we can just use RDX and RCX and R8/R9 for temps.
    # We need a counter for j.
    # Let's use R11 as j, and save/restore nrows? 
    # No, let's just put nrows in a stack slot? 
    # Or use RAX for i, and compare i against a saved nrows.
    # Let's save nrows in R10. 
    # For j, let's use R8.
    
    movq    %rdx, %r8       # r8 = j = start

.inner_loop:
    cmpq    %rcx, %r8       # if j >= end
    jge     .store_y

    # Load col[j]
    movq    (%r13, %r8, 8), %r9   # r9 = col[j]
    
    # Load val[j]
    movsd   (%r14, %r8, 8), %xmm1 # xmm1 = val[j]
    
    # Load x[col[j]]
    # x is in R15. Index is in R9.
    # Address = R15 + R9 * 8
    movsd   (%r15, %r9, 8), %xmm2 # xmm2 = x[col[j]]
    
    # Multiply
    mulsd   %xmm2, %xmm1
    
    # Add to accumulator
    addsd   %xmm1, %xmm0
    
    # Next j
    incq    %r8
    jmp     .inner_loop

.store_y:
    # Store y[i] = xmm0
    # y is in RBX. i is in RAX.
    movsd   %xmm0, (%rbx, %rax, 8)
    
    # Next row
    incq    %rax
    jmp     .row_loop

.done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spmv, .-spmv
