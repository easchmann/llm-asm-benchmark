.section .text
.globl histogram
histogram:
    pushq   %r12                    # Save callee-saved register
    movq    %rcx, %r12              # r12 = hist base pointer (preserved)

    # Zero hist using AVX2 (256-bit stores, 4 longs per store)
    vxorpd  %ymm0, %ymm0, %ymm0     # Zero ymm0

    # Compute nbins/4 (vector iterations) and nbins%4 (scalar remainder)
    movq    %rdx, %rax              # rax = nbins
    xorq    %rdx, %rdx              # Clear rdx for div
    movq    $4, %rcx                # Divisor = 4
    divq    %rcx                    # rax = nbins/4, rdx = nbins%4

    # Vector zeroing loop
    movq    %r12, %r8               # r8 = running pointer for zeroing
    testq   %rax, %rax
    jz      .Lzero_scalar
.Lzero_vector:
    vmovdqu %ymm0, (%r8)            # Store 4 zeroed longs (32 bytes)
    addq    $32, %r8
    decq    %rax
    jnz     .Lzero_vector

    # Scalar zeroing for remainder (0-3 elements)
.Lzero_scalar:
    testq   %rdx, %rdx
    jz      .Lhistogram
.Lzero_scalar_loop:
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %rdx
    jnz     .Lzero_scalar_loop

    # Histogram computation
    # rdi = n (remaining elements)
    # rsi = data pointer
    # r12 = hist base
.Lhistogram:
    cmpq    $4, %rdi
    jl      .Lremainder

    # Main loop: process 4 elements per iteration
.Lmain_loop:
    movq    (%rsi), %r8             # data[i]
    movq    8(%rsi), %r9            # data[i+1]
    movq    16(%rsi), %r10          # data[i+2]
    movq    24(%rsi), %r11          # data[i+3]

    addq    $1, (%r12, %r8, 8)      # hist[data[i]]++
    addq    $1, (%r12, %r9, 8)      # hist[data[i+1]]++
    addq    $1, (%r12, %r10, 8)     # hist[data[i+2]]++
    addq    $1, (%r12, %r11, 8)     # hist[data[i+3]]++

    addq    $32, %rsi               # Advance data pointer by 4 elements
    subq    $4, %rdi                # Decrement count by 4
    cmpq    $4, %rdi
    jge     .Lmain_loop

    # Remainder loop: process 1-3 elements
.Lremainder:
    testq   %rdi, %rdi
    jz      .Ldone
.Lremainder_loop:
    movq    (%rsi), %r8
    addq    $1, (%r12, %r8, 8)
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lremainder_loop

.Ldone:
    popq    %r12                    # Restore callee-saved register
    ret
