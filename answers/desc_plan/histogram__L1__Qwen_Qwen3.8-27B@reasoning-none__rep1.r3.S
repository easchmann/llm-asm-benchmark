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
    vpcmpeqq %xmm0, %xmm0, %ymm0   # ymm0 = 0 (all 32 bytes)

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
    # After the vector loop, r15 points to where scalar zeroing should start
    # which is hist + (nbins / 8) * 32
    # Compute remainder
    movq    %r13, %r11
    andq    $7, %r11            # r11 = nbins % 8 = remainder
.Lzero_scalar:
    testq   %r11, %r11
    je      .Lzero_complete
    movq    $0, (%r15)          # store 0 to current position
    addq    $8, %r15
    decq    %r11
    jmp     .Lzero_scalar

.Lzero_complete:
    # r13 = nbins, rbx = hist, r12 = data, r14 = n

    # ---- Main histogram loop ----
    xorq    %r11, %r11          # r11 = index i = 0

.Lmain_loop:
    cmpq    %r14, %r11
    jge     .Lmain_end
    movq    (%r12, %r11, 8), %r10   # r10 = data[i]
    leaq    (%rbx, %r10, 8), %r9    # r9 = &hist[data[i]]
    lock    incl    (%r9)           # atomic increment (single-threaded, but fine)
    incq    %r11
    jmp     .Lmain_loop

.Lmain_end:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size histogram, .-histogram
