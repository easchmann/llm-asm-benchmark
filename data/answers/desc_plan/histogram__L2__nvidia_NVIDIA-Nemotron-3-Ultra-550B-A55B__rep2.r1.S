.section .text, "ax", @progbits
.globl histogram
.type histogram, @function

histogram:
    # Arguments per System V AMD64 ABI:
    # RDI = n (number of data elements)
    # RSI = data pointer
    # RDX = nbins (number of histogram bins)
    # RCX = hist pointer (output array)

    # Copy arguments to working registers
    mov     %rdi, %r8          # R8 = n (will be used for vector loop counter)
    mov     %rdx, %r9          # R9 = nbins (will be used for zeroing loop counter)
    mov     %rsi, %r10         # R10 = current data pointer
    mov     %rcx, %r11         # R11 = current hist pointer (for zeroing)

    # Zero YMM0 (all 256 bits = 0)
    vxorpd  %ymm0, %ymm0, %ymm0

    # ------------------------------------------------------------
    # Phase 1: Zero the histogram array (hist[0 .. nbins-1] = 0)
    # ------------------------------------------------------------

    # Vector zeroing loop: process 4 bins (32 bytes) per iteration
    mov     %r9, %rax          # copy nbins
    shr     $2, %rax           # rax = nbins / 4
    test    %rax, %rax
    jz      zero_remainder

zero_vector_loop:
    vmovdqu %ymm0, (%r11)      # store 4 zeros (unaligned)
    add     $32, %r11          # advance hist pointer by 32 bytes
    dec     %rax
    jnz     zero_vector_loop

zero_remainder:
    # Scalar zeroing for remaining 0..3 bins
    mov     %rdx, %r9          # original nbins
    and     $3, %r9            # r9 = nbins % 4
    test    %r9, %r9
    jz      count_phase

zero_scalar_loop:
    movq    $0, (%r11)         # store 64-bit zero
    add     $8, %r11
    dec     %r9
    jnz     zero_scalar_loop

    # ------------------------------------------------------------
    # Phase 2: Count data elements into histogram
    # ------------------------------------------------------------

count_phase:
    # RCX still holds the base of hist (unchanged)
    # R10 holds data pointer
    # R8 holds n

    # Vector counting loop: process 4 elements per iteration
    # Use R9 as loop counter (free after zeroing phase) to avoid clobbering by lane extraction
    mov     %r8, %r9           # copy n
    shr     $2, %r9            # r9 = n / 4
    test    %r9, %r9
    jz      count_remainder

count_vector_loop:
    vmovdqu (%r10), %ymm0      # load 4 longs from data (unaligned)

    # Lane 0 (low 64 bits of XMM0)
    vmovq   %xmm0, %rax
    addq    $1, (%rcx, %rax, 8)

    # Lane 1 (bits 64..127 of XMM0)
    vpextrq $1, %xmm0, %rax
    addq    $1, (%rcx, %rax, 8)

    # Lanes 2 and 3 are in the upper 128 bits of YMM0
    vextracti128 $1, %ymm0, %xmm1   # XMM1 = upper 128 bits

    # Lane 2 (now low 64 bits of XMM1)
    vmovq   %xmm1, %rax
    addq    $1, (%rcx, %rax, 8)

    # Lane 3 (bits 64..127 of XMM1)
    vpextrq $1, %xmm1, %rax
    addq    $1, (%rcx, %rax, 8)

    add     $32, %r10          # advance data pointer by 32 bytes
    dec     %r9                # decrement loop counter (R9)
    jnz     count_vector_loop

count_remainder:
    # Scalar counting for remaining 0..3 elements
    mov     %rdi, %r8          # original n
    and     $3, %r8            # r8 = n % 4
    test    %r8, %r8
    jz      done

count_scalar_loop:
    mov     (%r10), %rax       # load one long
    addq    $1, (%rcx, %rax, 8)
    add     $8, %r10
    dec     %r8
    jnz     count_scalar_loop

done:
    ret

.size histogram, .-histogram
