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
    xorps   %xmm0, %xmm0
    movq    %r15, %rbx     # rbx = hist pointer for zeroing

    # Zero using 16-byte (2 long) chunks
    movq    %r14, %rcx     # rcx = nbins
    shrq    $1, %rcx       # number of 16-byte chunks
    jz      .Lzero_check_tail
.Lzero_sse_loop:
    movdqu  %xmm0, (%rbx)
    addq    $16, %rbx
    decq    %rcx
    jnz     .Lzero_sse_loop
.Lzero_check_tail:
    # Check if nbins is odd
    testq   $1, %r14
    je      .Lzero_done
    movdqu  %xmm0, (%rbx)
.Lzero_done:

    # Step 2: Build histogram
    # for i in 0..n-1: hist[data[i]] += 1
    movq    %r12, %rcx     # rcx = n (loop counter)
    xorl    %eax, %eax     # i = 0

    je      .Lhist_done
.Lhist_loop:
    # Load data[i] into rbx
    movq    (%r13, %rax, 8), %rbx   # rbx = data[i]
    # hist[rbx] += 1
    movq    (%r15, %rbx, 8), %rax
    addq    $1, %rax
    movq    %rax, (%r15, %rbx, 8)
    
    incq    %rax           # i++
    cmpq    %rcx, %rax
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
