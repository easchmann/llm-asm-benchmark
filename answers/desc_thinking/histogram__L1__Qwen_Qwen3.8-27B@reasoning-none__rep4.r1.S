    .file   "histogram.s"
    .globl  histogram
    .type   histogram, @function
histogram:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    movq    %rdi, %r12     # n
    movq    %rsi, %r13     # data
    movq    %rdx, %r14     # nbins
    movq    %rcx, %r15     # hist

    # Step 1: Zero hist[0..nbins-1]
    # Use 16-byte chunks with SSE, handle tail
    movq    %r15, %rbx     # rbx = hist pointer
    movq    %r14, %r11     # r11 = nbins
    
    # Zero using 16-byte chunks (2 longs each)
    movq    %r11, %r10     # r10 = number of 16-byte chunks
    shrq    $1, %r10
    jz      .Lzero_check_tail
.Lzero_sse_loop:
    # Zero 16 bytes at a time
    movq    $0, (%rbx)
    movq    $0, 8(%rbx)
    addq    $16, %rbx
    decq    %r10
    jnz     .Lzero_sse_loop
.Lzero_check_tail:
    # Check if nbins is odd - zero the last element
    testq   $1, %r11
    je      .Lzero_done
    movq    $0, (%rbx)
.Lzero_done:

    # Step 2: Build histogram
    # for i in 0..n-1: hist[data[i]] += 1
    movq    %r12, %r10     # r10 = n (loop counter)
    testq   %r10, %r10
    je      .Lhist_done
    
    xorl    %r11d, %r11d   # r11 = 0 (index i)
.Lhist_loop:
    # Load data[i] into rbx
    movq    (%r13, %r11, 8), %rbx   # rbx = data[i]
    # hist[rbx] += 1
    # hist pointer is r15, index is rbx
    movq    (%r15, %rbx, 8), %rax
    incq    %rax
    movq    %rax, (%r15, %rbx, 8)
    
    incq    %r11           # i++
    cmpq    %r10, %r11
    jl      .Lhist_loop
.Lhist_done:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size histogram, .-histogram
