    .text
    .globl histogram
    .type histogram, @function

histogram:
    # System V calling convention:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # r12 = data pointer (callee-saved)
    # r13 = hist pointer (callee-saved)
    # r14 = n (callee-saved)
    # r15 = nbins (callee-saved)
    
    # r8 = loop counter (caller-saved)
    # r9 = temporary for bin index (caller-saved)
    # r10 = temporary for data value (caller-saved)

    # Save callee-saved registers we plan to use
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Set up callee-saved registers
    movq    %rsi, %r12    # r12 = data
    movq    %rcx, %r13    # r13 = hist
    movq    %rdi, %r14    # r14 = n
    movq    %rdx, %r15    # r15 = nbins

    # Zero out hist array
    xorq    %r8, %r8      # r8 = 0, bin index for clearing

.Lclear_hist:
    cmpq    %r15, %r8     # if r8 >= nbins, done
    jge     .Lclear_done
    movq    $0, (%r13, %r8, 8)   # hist[r8] = 0
    incq    %r8
    jmp     .Lclear_hist

.Lclear_done:
    # Count elements
    xorq    %r8, %r8      # r8 = 0, data index

.Lcount_loop:
    cmpq    %r14, %r8     # if r8 >= n, done
    jge     .Ldone

    # Load data[r8] into r10
    movq    (%r12, %r8, 8), %r10   # r10 = data[r8]
    
    # Increment hist[r10]
    # Address of hist[r10] = r13 + r10 * 8
    incq    (%r13, %r10, 8)         # hist[r10]++

    incq    %r8
    jmp     .Lcount_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12

    ret

    .size histogram, .-histogram
