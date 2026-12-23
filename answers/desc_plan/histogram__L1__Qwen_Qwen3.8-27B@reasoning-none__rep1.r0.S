    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments (System V):
    #   %rdi = n
    #   %rsi = data
    #   %rdx = nbins
    #   %rcx = hist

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
    xorps   %xmm0, %xmm0        # zero a YMM register
    vpcmpeqd $0, %xmm0, %xmm0   # actually just use movaps/movdqu of zero
    # Better: use a register with zeros.
    pxor    %xmm0, %xmm0
    vmovdqu %xmm0, %ymm0        # ymm0 = 0 (all 32 bytes)

    # Number of 8-element chunks
    movq    %rbx, %r15          # r15 = current hist pointer for zeroing
    movq    %r13, %r11          # r11 = remaining count (nbins)
    movl    $8, %r10d           # chunk size in elements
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
    movq    %rbx, %r15
    # remainder = original nbins - (nbins/8 * 8)
    # We saved nbins in %r13, but %r13 was modified. Let's recompute.
    # Actually, we can compute remainder as: nbins - (chunks*8)
    # chunks = (nbins >> 3), so remainder = nbins & 7
    # But we overwrote %r13. Let me reload.
    movq    %r13, %r11          # r11 = nbins (we saved it in r13 before modifying r11)
    # Wait, I set r13 = nbins initially, then used r11 for the loop counter.
    # r13 still holds nbins.
    andl    $7, %r11d           # r11 = nbins & 7 = remainder
    # r15 already points to rbx + (nbins/8)*32
    # Actually, after the vector loop, r15 = rbx + (nbins/8)*32
    # So we just need to store remainder scalar elements from r15.
    xorl    %r10d, %r10d        # r10 = index for scalar zeroing
.Lzero_scalar:
    testl   %r11d, %r11d
    je      .Lzero_complete
    movl    $0, (%r15)          # store 0 to current position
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
    lock    incl    (%r9)           # atomic increment (or just load/add/store)
    # Since data and hist don't overlap and this is single-threaded, we can do:
    # movl (%r9), %eax; addl $1, %eax; movl %eax, (%r9)
    # But lock inc is also fine and simpler. Actually, let's avoid lock for speed.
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
