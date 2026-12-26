.globl histogram
histogram:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %rbx          # rbx = n
    movq %rsi, %r12          # r12 = data
    movq %rdx, %r13          # r13 = nbins
    movq %rcx, %r14          # r14 = hist

    # Zero out hist
    xorl %eax, %eax
    movq %r13, %rcx          # rcx = nbins
    leaq (%r14,%rcx,8), %r15 # r15 = end of hist

    # Align loop: use SSE2 (128-bit) for zeroing
    movdqa %xmm0, %xmm1      # zero xmm1 (via zeros)
    pxor %xmm0, %xmm0        # xmm0 = 0

    # Main zeroing loop: process 2 longs at a time (16 bytes)
    movq %r14, %rax
    addq %r14, %rcx          # rcx = hist + nbins*8 (unused now)
    subq %r14, %r15          # r15 = size in bytes (should be nbins*8)
    shrq $4, %r15            # number of 16-byte chunks
    je .Lzero_tail           # if zero, skip to tail

.Lzero_loop:
    movdqu %xmm0, (%rax)     # store 16 bytes (2 longs)
    addq $16, %rax
    decq %r15
    jnz .Lzero_loop

.Lzero_tail:
    # Handle remaining 1 long if size % 16 != 0
    movq %rbp, %r15          # reuse r15 as temp (will save/restore later)
    movq %r13, %r15
    andq $1, %r15            # check if odd number of longs
    testq %r15, %r15
    je .Lmain_loop
    movq $0, (%rax)          # zero last long

.Lmain_loop:
    # Main histogram loop: iterate i = 0 to n-1
    xorl %r15d, %r15d        # i = 0

.Lmain_loop_start:
    cmpq %rbx, %r15          # if i >= n, done
    jge .Lmain_done

    # Load data[i]
    movq (%r12,%r15,8), %rax  # rax = data[i]

    # Increment hist[rax]
    addq $1, (%r14,%rax,8)

    incq %r15
    jmp .Lmain_loop_start

.Lmain_done:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
