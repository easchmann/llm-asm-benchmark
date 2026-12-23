.section .text
.align 16
.globl histogram
.type histogram, @function

histogram:
    # Arguments per System V AMD64 ABI:
    # RDI = n (long)
    # RSI = data (const long*)
    # RDX = nbins (long)
    # RCX = hist (long*)

    # Save hist pointer in a register we keep (R8)
    mov     %rcx, %r8          # R8 = hist (base pointer for histogram)

    # ------------------------------------------------------------------
    # Zero the histogram array (hist[0..nbins-1] = 0)
    # Use AVX 256-bit stores (4 longs per iteration)
    # ------------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0    # YMM0 = 0

    mov     %rdx, %r9              # R9 = nbins
    mov     %r8, %r10              # R10 = current write pointer (starts at hist)
    mov     %r9, %r11
    shr     $2, %r11               # R11 = nbins / 4 (number of 256-bit chunks)
    test    %r11, %r11
    jz      .Lzero_remainder

.Lzero_vector:
    vmovdqu %ymm0, (%r10)          # store 4 zeros
    add     $32, %r10              # advance pointer by 32 bytes (4 longs)
    dec     %r11
    jnz     .Lzero_vector

.Lzero_remainder:
    and     $3, %r9                # R9 = nbins % 4
    jz      .Lcount_setup
    xor     %rax, %rax             # RAX = 0
.Lzero_scalar:
    mov     %rax, (%r10)           # store one zero
    add     $8, %r10
    dec     %r9
    jnz     .Lzero_scalar

    # ------------------------------------------------------------------
    # Counting loop: for each data[i], do hist[data[i]]++
    # Process 4 elements per iteration (scalar loads, scalar increments)
    # ------------------------------------------------------------------
.Lcount_setup:
    mov     %rdi, %r9              # R9 = n
    shr     $2, %r9                # R9 = n / 4
    test    %r9, %r9
    jz      .Lcount_remainder

.Lcount_loop:
    # Load 4 data values
    mov     (%rsi), %rax
    mov     8(%rsi), %rdx
    mov     16(%rsi), %r10
    mov     24(%rsi), %r11

    # Increment corresponding histogram bins
    incq    (%r8, %rax, 8)
    incq    (%r8, %rdx, 8)
    incq    (%r8, %r10, 8)
    incq    (%r8, %r11, 8)

    add     $32, %rsi              # advance data pointer by 4 elements
    dec     %r9
    jnz     .Lcount_loop

.Lcount_remainder:
    and     $3, %rdi               # RDI = n % 4
    jz      .Ldone

.Lcount_scalar:
    mov     (%rsi), %rax
    incq    (%r8, %rax, 8)
    add     $8, %rsi
    dec     %rdi
    jnz     .Lcount_scalar

.Ldone:
    ret

.size histogram, .-histogram
