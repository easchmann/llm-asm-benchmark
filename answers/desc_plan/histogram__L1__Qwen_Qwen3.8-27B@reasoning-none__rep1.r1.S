    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments (System V x86-64 Linux):
    #   %rdi = n (number of data elements)
    #   %rsi = data pointer (array of long)
    #   %rdx = nbins (number of bins)
    #   %rcx = hist pointer (array of long)

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14          # r14 = n
    movq    %rsi, %r12          # r12 = data
    movq    %rdx, %r13          # r13 = nbins
    movq    %rcx, %rbx          # rbx = hist pointer

    # ---- Zero out hist using AVX2 (256-bit stores of 0) ----
    # We zero nbins 8-byte elements.
    # Use 256-bit stores (8 elements each) for the bulk, then scalar for remainder.
    vpcmpeqd $0, %xmm0, %ymm0   # ymm0 = 0 (all 32 bytes)

    movq    %rbx, %r15          # r15 = current hist pointer for zeroing
    movq    %r13, %r11          # r11 = nbins (temp copy)
    shrl    $3, %r11            # r11 = nbins / 8 (number of 256-bit chunks)

.Lzero_loop:
    testq   %r11, %r11
    je      .Lzero_done
    vmovdqu %ymm0, (%r15)       # store 32 bytes of zero
    addq    $32, %r15
    decq    %r11
    jmp     .Lzero_loop

.Lzero_done:
    # Handle remainder (nbins % 8)
    movq    %rbx, %r15          # reset r15 to start of hist
    addq    %r15, %r15          # r15 = hist + 8*hist (this is wrong, let me fix)
    # Let's just recompute: r15 should be hist + (nbins - (nbins%8)) * 8
    # Simpler: r15 = rbx + (nbins - (nbins % 8)) * 8
    # But we can just use the fact that after the vector loop, r15 = rbx + (nbins/8)*32
    # Wait, we overwrote r15. Let's just compute remainder and loop from the end.
    # Actually, let's keep it simple:
    # After vector loop, the position where scalar zeroing should start is:
    #   rbx + (nbins / 8) * 32
    # Let's recompute that.
    movq    %r13, %r11          # r11 = nbins
    shrq    $3, %r11            # r11 = nbins / 8
    leaq    (%rbx, %r11, 32), %r15  # r15 = rbx + (nbins/8) * 32
    # Now r13 still holds nbins (we only read from it, didn't modify it)
    movq    %r13, %r11
    andl    $7, %r11d           # r11 = nbins & 7 = remainder
.Lzero_scalar:
    testl   %r11d, %r11d
    je      .Lzero_complete
    movl    $0, (%r15)          # store 0 to current position (4 bytes is enough for high 4 bytes of 64-bit? No, need 8)
    # Actually, storeq would be better, but we're storing 0, so:
    movl    $0, (%r15)
    movl    $0, 4(%r15)
    addq    $8, %r15
    decq    %r11
    jmp     .Lzero_scalar

.Lzero_complete:
    # r13 = nbins, rbx = hist, r12 = data, r14 = n

    # ---- Main histogram loop ----
    xorq    %r11, %r11          # r11 = index i = 0
    cmpq    %r14, %r11
    jge     .Lmain_end

.Lmain_loop:
    movq    (%r12, %r11, 8), %r10   # r10 = data[i]
    leaq    (%rbx, %r10, 8), %r9    # r9 = &hist[data[i]]
    lock    incl    (%r9)           # atomic increment (single-threaded, but fine)
    incq    %r11
    cmpq    %r14, %r11
    jl      .Lmain_loop

.Lmain_end:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size histogram, .-histogram
