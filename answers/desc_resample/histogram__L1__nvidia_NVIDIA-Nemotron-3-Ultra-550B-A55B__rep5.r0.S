# histogram.S
# x86-64 assembly implementation of histogram function
# Uses AVX2 for zeroing, scalar loop for counting (unrolled)
# GNU assembler, AT&T syntax, System V ABI

.section .text
.global histogram
.type histogram, @function

histogram:
    # Arguments (System V AMD64 ABI):
    #   rdi = n (number of elements)
    #   rsi = data (const long*)
    #   rdx = nbins (number of bins)
    #   rcx = hist (long* output)

    # Save caller-saved registers we will use for pointers/counters
    mov     %rsi, %r10          # r10 = data pointer
    mov     %rdi, %r11          # r11 = n

    # Zero out hist array (size nbins * 8 bytes) using 256-bit stores (4 longs per iteration)
    xor     %rax, %rax          # byte offset = 0
    mov     %rdx, %r8
    shr     $2, %r8             # r8 = nbins / 4 (number of 4-element chunks)
    vxorps  %ymm0, %ymm0, %ymm0 # ymm0 = 4 zeros
    test    %r8, %r8
    jz      .zero_remainder

.zero_loop:
    vmovdqu %ymm0, (%rcx, %rax) # store 4 zeros
    add     $32, %rax           # advance by 32 bytes (4 * 8)
    dec     %r8
    jnz     .zero_loop

.zero_remainder:
    mov     %rdx, %r9
    and     $3, %r9             # r9 = nbins % 4
    test    %r9, %r9
    jz      .hist_loop
    lea     (%rcx, %rax), %rsi  # rsi points to first remainder bin
.zero_rem_loop:
    movq    $0, (%rsi)
    add     $8, %rsi
    dec     %r9
    jnz     .zero_rem_loop

.hist_loop:
    # Histogram computation: for each data[i], hist[data[i]]++
    # Use unrolled scalar loop (4 elements per iteration)
    mov     %r10, %rsi          # rsi = data pointer
    mov     %r11, %rdi          # rdi = n
    test    %rdi, %rdi
    jz      .done

    mov     %rdi, %r8
    shr     $2, %r8             # r8 = n / 4
    jz      .scalar_remainder

.unrolled_loop:
    # Load 4 indices
    mov     (%rsi), %rax
    addq    $1, (%rcx, %rax, 8)
    mov     8(%rsi), %rax
    addq    $1, (%rcx, %rax, 8)
    mov     16(%rsi), %rax
    addq    $1, (%rcx, %rax, 8)
    mov     24(%rsi), %rax
    addq    $1, (%rcx, %rax, 8)
    add     $32, %rsi
    dec     %r8
    jnz     .unrolled_loop

.scalar_remainder:
    and     $3, %rdi            # rdi = n % 4
    jz      .done
.scalar_loop:
    mov     (%rsi), %rax
    addq    $1, (%rcx, %rax, 8)
    add     $8, %rsi
    dec     %rdi
    jnz     .scalar_loop

.done:
    vzeroupper                  # Clean up YMM state for legacy SSE code
    ret

.size histogram, .-histogram
