    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments: rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Save arguments to non-volatile registers (callee-saved: rbx, r12-r15)
    # Actually, we only need them for the duration of the function.
    # We can use r12-r15 which are callee-saved, but since we're not calling
    # any other functions, we can use any registers. However, to be safe and
    # follow good practice, let's save what we need.

    # Let's use:
    # r12 = nbins
    # r13 = hist
    # r14 = n
    # r15 = data

    mov     r12, rdx      # r12 = nbins
    mov     r13, rcx      # r13 = hist
    mov     r14, rdi      # r14 = n
    mov     r15, rsi      # r15 = data

    # Step 1: Clear hist[0..nbins-1] to zero
    mov     rax, r12      # rax = counter = nbins
    mov     rbx, r13      # rbx = pointer to current hist element
    xor     r11, r11      # r11 = 0 (value to store)
    test    rax, rax
    je      .Lclear_done
.Lclear_loop:
    mov     QWORD PTR [rbx], r11
    add     rbx, 8
    dec     rax
    jnz     .Lclear_loop
.Lclear_done:

    # Step 2: Count occurrences
    # For i = 0 to n-1: hist[data[i]]++
    mov     rax, r14      # rax = counter = n
    mov     rbx, r15      # rbx = pointer to current data element
    test    rax, rax
    je      .Lcount_done
.Lcount_loop:
    mov     r11, QWORD PTR [rbx]   # r11 = data[i] (the bin index)
    add     rbx, 8                 # advance data pointer
    inc     QWORD PTR [r13 + r11*8] # hist[data[i]]++
    dec     rax
    jnz     .Lcount_loop
.Lcount_done:

    ret
    .size histogram, .-histogram
