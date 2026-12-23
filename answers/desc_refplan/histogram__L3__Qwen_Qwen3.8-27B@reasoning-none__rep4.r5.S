    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments (System V):
    #   %rdi = n
    #   %rsi = data
    #   %rdx = nbins
    #   %rcx = hist

    # Save values into callee-saved registers so we can use them across loops
    movq    %rdx, %r12      # r12 = nbins
    movq    %rcx, %r13      # r13 = hist
    movq    %rdi, %r14      # r14 = n
    movq    %rsi, %r15      # r15 = data

    # Step 1: Clear hist[0..nbins-1] to zero
    movq    %r12, %rax      # rax = nbins (counter)
    testq   %rax, %rax
    je      .Lclear_done

.Lclear_loop:
    movq    $0, (%r13)      # hist[0] = 0
    addq    $8, %r13
    decq    %rax
    jnz     .Lclear_loop
.Lclear_done:

    # Step 2: Count occurrences
    movq    %r14, %rax      # rax = n (counter)
    movq    %r15, %rbx      # rbx = data pointer
    testq   %rax, %rax
    je      .Lcount_done

.Lcount_loop:
    movq    (%rbx), %r11    # r11 = data[i]
    addq    $8, %rbx        # advance data pointer
    addq    $1, (%r13, %r11, 8)  # hist[data[i]]++
    decq    %rax
    jnz     .Lcount_loop
.Lcount_done:

    ret
    .size histogram, .-histogram
