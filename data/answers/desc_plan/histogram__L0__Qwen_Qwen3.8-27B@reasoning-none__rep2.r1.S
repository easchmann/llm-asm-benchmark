    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments (System V AMD64 ABI):
    # rdi: n
    # rsi: data
    # rdx: nbins
    # rcx: hist

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # r14 = hist pointer (we'll use this for zeroing, then restore base)
    movq    %rcx, %r14
    # r15 = base hist pointer for counting phase
    movq    %rcx, %r15

    # r12 = nbins (for zeroing)
    movq    %rdx, %r12

    # Phase 1: Zero out hist array
    # Calculate number of 32-byte chunks (4 longs each)
    movq    %r12, %r13
    shrq    $2, %r13

    # ymm0 = 0
    vpxorq  %ymm0, %ymm0, %ymm0

    # Loop: store 4 zeros at a time
zero_loop:
    testq   %r13, %r13
    jz      zero_tail
    vmovdqu %ymm0, (%r14)
    addq    $32, %r14
    decq    %r13
    jmp     zero_loop

zero_tail:
    # Handle remaining elements (0 to 3)
    movq    %r12, %r13   # r13 = nbins again
    andq    $3, %r13     # r13 = nbins % 4

tail_loop:
    testq   %r13, %r13
    jz      done_zero
    movq    $0, (%r14)
    addq    $8, %r14
    decq    %r13
    jmp     tail_loop

done_zero:
    # Phase 2: Count histogram
    # r15 = hist base pointer
    # r13 = data pointer
    # r12 = n (loop counter)
    movq    %rsi, %r13   # r13 = data pointer
    movq    %rdi, %r12   # r12 = n

    # Counting loop
count_loop:
    testq   %r12, %r12
    jz      done_count

    # Load data element
    movq    (%r13), %rax  # rax = data[i]
    addq    $8, %r13      # advance data pointer
    decq    %r12          # decrement n

    # Compute address in hist: hist[rax]
    # Address = r15 + rax * 8
    leaq    (%r15,%rax,8), %r11   # r11 = &hist[data[i]]
    incq    (%r11)                 # increment hist[data[i]]

    jmp     count_loop

done_count:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size histogram, .-histogram
