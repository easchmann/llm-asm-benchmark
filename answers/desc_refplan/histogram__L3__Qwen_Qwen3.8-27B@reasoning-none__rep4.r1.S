    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments (System V):
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    # Save arguments to callee-saved registers for convenience
    # Actually, since we don't call any functions, we can use caller-saved too.
    # But let's use callee-saved to be safe, or just keep them in registers.
    # Let's use:
    # r12 = nbins
    # r13 = hist
    # r14 = n
    # r15 = data
    # rax = loop counter / temporary
    # rbx = pointer temporary
    # r11 = value temporary

    mov     r12, rdx      # r12 = nbins
    mov     r13, rcx      # r13 = hist
    mov     r14, rdi      # r14 = n
    mov     r15, rsi      # r15 = data

    # Step 1: Clear hist[0..nbins-1] to zero
    # Loop: for b = 0 to nbins-1: hist[b] = 0
    mov     rax, r12      # rax = counter (nbins)
    mov     rbx, r13      # rbx = pointer to hist
    xor     r11, r11      # r11 = 0
    test    rax, rax
    je      .Lclear_done

.Lclear_loop:
    movq    (rbx), r11    # hist[0] = 0
    add     rbx, 8
    dec     rax
    jnz     .Lclear_loop
.Lclear_done:

    # Step 2: Count occurrences
    # Loop: for i = 0 to n-1: hist[data[i]]++
    mov     rax, r14      # rax = counter (n)
    mov     rbx, r15      # rbx = pointer to data
    test    rax, rax
    je      .Lcount_done

.Lcount_loop:
    mov     r11, QWORD PTR (rbx)   # r11 = data[i]
    add     rbx, 8                 # advance data pointer
    inc     QWORD PTR (r13, r11, 8) # hist[data[i]]++
    dec     rax
    jnz     .Lcount_loop
.Lcount_done:

    ret
    .size histogram, .-histogram
