.section .text
.globl histogram
.type histogram, @function
histogram:
    pushq %rbx                     # Save callee-saved register

    # ------------------------------------------------------------
    # Zero the histogram array (hist[0..nbins-1] = 0)
    # rcx = hist (base), rdx = nbins
    # ------------------------------------------------------------
    vxorpd %ymm0, %ymm0, %ymm0     # Zero YMM0 (4 x 64-bit zeros)
    movq %rcx, %r8                 # r8 = running pointer for hist
    movq %rdx, %rbx                # rbx = nbins
    shrq $2, %rbx                  # rbx = nbins / 4 (vector iterations)
    testq %rbx, %rbx
    jz .Lzero_remainder            # Skip vector loop if nbins < 4

.Lzero_vector:
    vmovdqu %ymm0, (%r8)           # Store 4 zeros (32 bytes)
    addq $32, %r8                  # Advance pointer by 4 elements
    decq %rbx
    jnz .Lzero_vector

.Lzero_remainder:
    movq %rdx, %rbx                # rbx = nbins
    andq $3, %rbx                  # rbx = nbins % 4 (remainder count)
    testq %rbx, %rbx
    jz .Lhistogram_init            # No remainder

    xorq %rax, %rax                # Zero value for scalar stores
.Lzero_rem_loop:
    movq %rax, (%r8)               # Store one zero
    addq $8, %r8
    decq %rbx
    jnz .Lzero_rem_loop

    # ------------------------------------------------------------
    # Build histogram: for each data[i] increment hist[data[i]]
    # rsi = data, rcx = hist (base), rdi = n
    # ------------------------------------------------------------
.Lhistogram_init:
    movq %rdi, %rbx                # rbx = n
    shrq $2, %rbx                  # rbx = n / 4 (vector iterations)
    movq %rdi, %r8
    andq $3, %r8                   # r8 = n % 4 (remainder count)

    testq %rbx, %rbx
    jz .Lhist_remainder            # Skip vector loop if n < 4

.Lhist_vector:
    # Load 4 indices from data (rsi)
    movq (%rsi), %rax
    movq 8(%rsi), %rdx
    movq 16(%rsi), %r9
    movq 24(%rsi), %r10

    # Increment corresponding histogram bins
    incq (%rcx, %rax, 8)
    incq (%rcx, %rdx, 8)
    incq (%rcx, %r9, 8)
    incq (%rcx, %r10, 8)

    addq $32, %rsi                 # Advance data pointer by 4 elements
    decq %rbx
    jnz .Lhist_vector

.Lhist_remainder:
    testq %r8, %r8
    jz .Ldone

.Lhist_rem_loop:
    movq (%rsi), %rax
    incq (%rcx, %rax, 8)
    addq $8, %rsi
    decq %r8
    jnz .Lhist_rem_loop

.Ldone:
    popq %rbx
    ret

.size histogram, .-histogram
