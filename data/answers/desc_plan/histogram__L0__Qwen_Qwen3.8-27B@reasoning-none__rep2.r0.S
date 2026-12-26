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

    # r14 = hist pointer
    movq    %rcx, %r14
    
    # r12 = nbins (for zeroing)
    movq    %rdx, %r12

    # Phase 1: Zero out hist array
    # r12 holds nbins
    # r14 holds hist pointer

    # If nbins == 0, skip zeroing (but nbins >= 1 per spec)
    # Calculate number of 32-byte chunks (4 longs each)
    # We'll use r13 as the loop counter for vector stores
    # r12 currently has nbins
    
    # Compute nbins / 4 and nbins % 4
    # Use mov into rax for division? No, just use idiv or shifts if power of 2.
    # nbins is not necessarily power of 2.
    # Let's do: count = nbins >> 2  (integer division by 4)
    # tail = nbins & 3
    
    # But wait, if we use YMM, we store 4 longs at a time.
    # We need to zero out the entire array.
    
    # Let's use a loop for the vector part.
    # r13 = nbins / 4
    movq    %r12, %r13
    shrq    $2, %r13
    
    # If r13 is 0, no vector stores needed
    # ymm0 = 0
    vpxorq  %ymm0, %ymm0, %ymm0

    # Loop: store 4 zeros at a time
    # r14 is the current write pointer for hist
    # r13 is the count of 32-byte chunks to write
    zero_loop:
    testq   %r13, %r13
    jz      zero_tail
    vmovdqu %ymm0, (%r14)
    addq    $32, %r14
    decq    %r13
    jmp     zero_loop

zero_tail:
    # Handle remaining elements (0 to 3)
    # The number of remaining elements is nbins % 4
    # We already advanced r14 by (nbins/4)*32 bytes
    # Now we need to zero out the rest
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
    # r14 is now pointing past the end of hist, but we need the base address
    # We lost the base hist pointer because r14 was used for writing
    # We need to restore the base hist pointer
    # We didn't save it separately! We moved rcx to r14, then incremented r14.
    # We need the base hist pointer for the counting phase.
    # Let's fix this: save the base hist pointer in r15 first, or reload it.
    # Actually, we can just use the original rcx value. But we overwrote r14.
    # Let's re-read the base from the argument. But rcx is volatile, we might have clobbered it?
    # We haven't touched rcx since the start. So rcx still holds the original hist pointer.
    # However, it's better practice to save it. Let's use r15 for the base hist pointer.
    
    # Move the original hist pointer to r15
    movq    %rcx, %r15
    
    # r15 = hist base pointer
    # r16? No, only r15 is available for data pointer.
    # Let's use:
    # r15 = hist base
    # r12 = n (loop counter)
    # rsi = data pointer (we can keep using rsi, it's volatile but we're in the function)
    # Actually, let's move data pointer to r13 to free up rsi? Or just use rsi.
    # Let's use r13 for data pointer.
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
    # hist base is r15, element size is 8 bytes
    # Address = r15 + rax * 8
    leaq    (%r15,%rax,8), %r13_tmp  # Can't use r13, it's data pointer
    # Let's use rax for the offset calculation
    movq    %rax, %r13     # r13 = rax (temporarily, we've already advanced data ptr)
    leaq    (%r15,%rax,8), %r13  # Wait, rax is still the index. Let me re-do this.
    
    # Cleaner approach:
    # After loading data into rax, we need to compute hist + rax*8
    # Let's use a different register for the address
    # We have rbx available (saved)
    movq    %rax, %rbx
    leaq    (%r15,%rbx,8), %r11   # r11 = &hist[data[i]]
    incq    (%r11)                 # increment hist[data[i]]
    # Note: r11 is volatile, so no need to save/restore
    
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
