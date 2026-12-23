    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments (System V):
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    # Step 1: Clear hist[0..nbins-1] to zero
    # Use r12 = nbins, r13 = hist, r14 = n, r15 = data (callee-saved)
    movq    r12, rdx      # r12 = nbins
    movq    r13, rcx      # r13 = hist
    movq    r14, rdi      # r14 = n
    movq    r15, rsi      # r15 = data

    # Clear hist
    movq    rax, r12      # rax = counter
    testq   rax, rax
    je      .Lclear_done

.Lclear_loop:
    movabsq $0, %r11       # 0 in r11
    movq    %r11, (%r13)   # hist[0] = 0
    addq    $8, %r13
    decq    %rax
    jnz     .Lclear_loop
.Lclear_done:

    # Step 2: Count occurrences
    movq    rax, r14      # rax = counter (n)
    movq    rbx, r15      # rbx = data pointer
    testq   rax, rax
    je      .Lcount_done

.Lcount_loop:
    movq    (%rbx), %r11  # r11 = data[i]
    addq    $8, %rbx      # advance data pointer
    addq    $1, (%r13, %r11, 8)  # hist[data[i]]++
    decq    %rax
    jnz     .Lcount_loop
.Lcount_done:

    ret
    .size histogram, .-histogram
