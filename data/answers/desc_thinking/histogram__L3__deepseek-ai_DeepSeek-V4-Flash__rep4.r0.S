    .text
    .globl histogram
histogram:
    # Zero out hist array
    xorl %eax, %eax
.Lzero_loop:
    testq %rdx, %rdx
    jle .Lzero_done
    movq $0, (%rcx, %rax, 8)
    incq %rax
    decq %rdx
    jmp .Lzero_loop
.Lzero_done:
    # Restore nbins (since we destroyed it)
    movq %rdx, %r8

    # Early exit if n <= 0 or nbins <= 0 (but we know they are ≥1)
    testq %rsi, %rsi
    jle .Ldone
    testq %r8, %r8
    jle .Ldone

    # Vectorized approach: process multiple elements at a time
    # We can use ymm registers for 8 longs at a time (AVX2)
    movq %rsi, %rax          # rax = n
    movq %rdi, %r9           # r9 = data pointer
    movq %rcx, %r10          # r10 = hist pointer
    movq %r8, %r11           # r11 = nbins

    # Check if nbins is small enough to fit in regs for fast index bias
    # We'll do per-element histogram using gather-free approach:
    # Since all values are in [0, nbins-1], we can simply use them as indices.

    # Simple scalar version (no vectorization due to data-dependent indexing)
    # To improve, we can process up to 8 elements per iteration using
    # vpgatherqq (AVX2) but that uses 64-bit indices.
    # Let's do scalar for correctness and simplicity.

    # Scalar loop over n elements
    xorl %edx, %edx          # i = 0
.Lscalar_loop:
    cmpq %rax, %rdx
    jge .Ldone
    movq (%r9, %rdx, 8), %r11  # val = data[i]
    incq (%r10, %r11, 8)       # hist[val]++
    incq %rdx
    jmp .Lscalar_loop

.Ldone:
    ret
