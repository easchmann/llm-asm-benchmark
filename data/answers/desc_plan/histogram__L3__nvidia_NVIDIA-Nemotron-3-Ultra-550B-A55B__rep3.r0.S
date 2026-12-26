.text
.globl histogram
.type histogram, @function
histogram:
    # Allocate 32-byte temporary buffer on stack for index extraction
    subq $32, %rsp

    # Zero-initialize hist array (RCX) of length nbins (RDX)
    vxorps %ymm0, %ymm0, %ymm0          # YMM0 = 0

    # Vectorized zeroing: 4 bins per iteration (32 bytes)
    movq %rdx, %r8                      # R8 = nbins
    shrq $2, %r8                        # R8 = nbins / 4
    xorq %r9, %r9                       # R9 = element index (0, 4, 8, ...)
    testq %r8, %r8
    jz .Lzero_scalar

.Lzero_vec:
    vmovdqu %ymm0, (%rcx, %r9, 8)       # Store 4 zeros to hist[index]
    addq $4, %r9
    decq %r8
    jnz .Lzero_vec

.Lzero_scalar:
    # Scalar zeroing for remaining bins (nbins % 4)
    movq %rdx, %r10
    andq $3, %r10                       # R10 = nbins % 4
    testq %r10, %r10
    jz .Lmain_loop

.Lzero_scalar_loop:
    movq $0, (%rcx, %r9, 8)
    addq $1, %r9
    decq %r10
    jnz .Lzero_scalar_loop

# Main histogram computation
.Lmain_loop:
    # RDI = n, RSI = data
    movq %rdi, %r8                      # R8 = n
    shrq $2, %r8                        # R8 = n / 4 (vector iterations)
    movq %rdi, %r9                      # R9 = n
    andq $3, %r9                        # R9 = n % 4 (scalar iterations)
    testq %r8, %r8
    jz .Lscalar_loop

.Lvec_loop:
    vmovdqu (%rsi), %ymm0               # Load 4 indices from data (unaligned)
    vmovdqu %ymm0, (%rsp)               # Store to stack buffer (unaligned)

    movq (%rsp), %r11                   # Extract index 0
    incq (%rcx, %r11, 8)                # hist[index0]++
    movq 8(%rsp), %r11                  # Extract index 1
    incq (%rcx, %r11, 8)                # hist[index1]++
    movq 16(%rsp), %r11                 # Extract index 2
    incq (%rcx, %r11, 8)                # hist[index2]++
    movq 24(%rsp), %r11                 # Extract index 3
    incq (%rcx, %r11, 8)                # hist[index3]++

    addq $32, %rsi                      # Advance data pointer by 4 elements
    decq %r8
    jnz .Lvec_loop

.Lscalar_loop:
    testq %r9, %r9
    jz .Ldone

.Lscalar_loop_body:
    movq (%rsi), %r11                   # Load index
    incq (%rcx, %r11, 8)                # Increment histogram bin
    addq $8, %rsi                       # Advance data pointer by 1 element
    decq %r9
    jnz .Lscalar_loop_body

.Ldone:
    addq $32, %rsp                      # Deallocate stack buffer
    vzeroupper                          # Avoid AVX-SSE transition penalty
    ret

.size histogram, .-histogram
