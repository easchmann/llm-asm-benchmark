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
    # Stack +0x28 = y (7th argument, since 1-6 are in registers)

    # Prologue
    # We need to save the 7th argument (y) from the stack before we mess with RSP.
    # At entry, RSP points to the 7th argument (y).
    
    # Save y to a callee-saved register immediately? No, let's set up stack frame first.
    # But we need to be careful: if we push RBP, RSP changes, so [RSP] no longer points to y.
    
    # Let's save the arguments to callee-saved registers.
    # We will use:
    # %r12: rowptr
    # %r13: col
    # %r14: val
    # %r15: x
    # %rbx: y
    # %r10: nrows
    # %rax: row index i
    
    # First, save y from the stack. It is at (%rsp) at entry.
    # We will store it in %rbx.
    
    # Standard prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # At this point:
    # Entry RSP = S
    # [S] = y
    # 
    # push %rbp -> RSP = S-8. [S-8] = old RBP.
    # push %rbx -> RSP = S-16.
    # push %r12 -> RSP = S-24.
    # push %r13 -> RSP = S-32.
    # push %r14 -> RSP = S-40.
    # push %r15 -> RSP = S-48.
    #
    # We need to load y from [S].
    # Current RSP is S-48.
    # S = RSP + 48.
    # So y is at 48(%rsp).

    # Load arguments into callee-saved registers
    movq    48(%rsp), %rbx  # rbx = y
    movq    %rdx, %r12      # rowptr
    movq    %rcx, %r13      # col
    movq    %r8,  %r14      # val
    movq    %r9,  %r15      # x
    movq    %rdi, %r10      # nrows

    # Initialize row counter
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
    # We use R8 for j (volatile)
    # R9 for column index (volatile)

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
