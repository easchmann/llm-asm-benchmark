.section .text
.globl histogram
.type histogram, @function
histogram:
    # Arguments per System V AMD64 ABI:
    # RDI = n (long)
    # RSI = data (const long *)
    # RDX = nbins (long)
    # RCX = hist (long *)

    # Save n and hist base to caller-saved registers (R8, R9)
    # because rep stosq clobbers RDI, RCX, RAX.
    movq    %rdi, %r8           # R8 = n
    movq    %rcx, %r9           # R9 = hist

    # Zero-initialize hist[0..nbins-1]
    # RDI = destination (hist), RCX = count (nbins), RAX = value (0)
    movq    %rcx, %rdi          # RDI = hist
    movq    %rdx, %rcx          # RCX = nbins
    xorq    %rax, %rax          # RAX = 0
    cld                         # Ensure direction flag is clear
    rep stosq                   # Zero hist array

    # Set up main loop registers
    # RCX = loop counter (n), RDI = data pointer, RSI = hist base
    movq    %r8, %rcx           # RCX = n
    movq    %rsi, %rdi          # RDI = data
    movq    %r9, %rsi           # RSI = hist

    # Process 4 elements per iteration while at least 4 remain
    cmpq    $4, %rcx
    jb      .Lcleanup           # If n < 4, skip vectorized loop

.Lmain_loop:
    # Load 4 indices from data
    movq    (%rdi), %rax
    movq    8(%rdi), %r8
    movq    16(%rdi), %r10
    movq    24(%rdi), %r11

    # Increment corresponding histogram bins
    incq    (%rsi, %rax, 8)
    incq    (%rsi, %r8, 8)
    incq    (%rsi, %r10, 8)
    incq    (%rsi, %r11, 8)

    # Advance pointers and counter
    addq    $32, %rdi           # data += 4
    subq    $4, %rcx            # n -= 4
    cmpq    $4, %rcx
    jae     .Lmain_loop         # Continue if n >= 4 (unsigned)

.Lcleanup:
    # Handle remaining 0-3 elements
    testq   %rcx, %rcx
    jz      .Ldone

.Lcleanup_loop:
    movq    (%rdi), %rax
    incq    (%rsi, %rax, 8)
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lcleanup_loop

.Ldone:
    ret

.size histogram, .-histogram
