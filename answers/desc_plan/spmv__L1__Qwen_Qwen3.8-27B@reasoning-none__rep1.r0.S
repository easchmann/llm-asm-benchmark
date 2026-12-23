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
    # After 7 pushes (rbp, rbx, r12, r13, r14, r15, r11), 
    # the 7th argument is at original rsp + 0x28.
    # Current rsp = original rsp - 7*8 = original rsp - 0x38.
    # So y is at [rsp + 0x38 + 0x28] = [rsp + 0x60].
    movq    0x60(%rsp), %r11      # %r11 = y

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
    jl      .Ltail_loop       # if r10 + 4 > end_idx, go to tail

    # Load 4 col indices
    # col[k], col[k+1], col[k+2], col[k+3]
    # Address: r13 + r10*8
    vmovdqu (%r13, %r10, 8), %ymm1

    # Gather x[col[k]] etc.
    # Base: r15 (x)
    # Indices: ymm1 (4x 64-bit)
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
    testq   %r10, %r10
    cmpq    %r10, %rdi
    jge     .Lreduce_acc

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
    jl      .Ltail_loop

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
