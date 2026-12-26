.section .text
.globl histogram
.type histogram, @function
histogram:
    # Arguments (System V AMD64 ABI):
    # RDI = n (number of elements)
    # RSI = data (input array pointer)
    # RDX = nbins (number of bins)
    # RCX = hist (output histogram pointer)

    # --- Zero initialize hist array using AVX2 (32 bytes / iteration = 4 longs) ---
    mov     %rdx, %r8              # r8 = nbins
    mov     %rcx, %r9              # r9 = hist pointer
    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 = 0
    test    %r8, %r8
    jz      .L_main_setup          # nbins >= 1 per constraints, but safe guard

    mov     %r8, %r10
    shr     $2, %r10               # r10 = nbins / 4
    test    %r10, %r10
    jz      .L_zero_rem

.L_zero_vec:
    vmovupd %ymm0, (%r9)           # Store 4 zero longs
    add     $32, %r9
    dec     %r10
    jnz     .L_zero_vec

.L_zero_rem:
    and     $3, %r8                # r8 = nbins % 4
    jz      .L_main_setup
    movq    $0, (%r9)
    dec     %r8
    jz      .L_main_setup
    movq    $0, 8(%r9)
    dec     %r8
    jz      .L_main_setup
    movq    $0, 16(%r9)

    # --- Main histogram loop (process 4 elements per iteration) ---
.L_main_setup:
    mov     %rdi, %r9              # r9 = n
    mov     %rsi, %r10             # r10 = data pointer
    mov     %rcx, %r11             # r11 = hist pointer
    shr     $2, %r9                # r9 = n / 4
    test    %r9, %r9
    jz      .L_main_rem

.L_main_vec:
    # Load 4 values from data
    mov     (%r10), %rax
    mov     8(%r10), %r8
    mov     16(%r10), %rdx
    mov     24(%r10), %rsi

    # Increment corresponding histogram bins
    incq    (%r11, %rax, 8)
    incq    (%r11, %r8, 8)
    incq    (%r11, %rdx, 8)
    incq    (%r11, %rsi, 8)

    add     $32, %r10              # Advance data pointer by 4 * 8 bytes
    dec     %r9
    jnz     .L_main_vec

    # --- Remainder loop (n % 4 elements) ---
.L_main_rem:
    mov     %rdi, %r9              # r9 = n
    and     $3, %r9                # r9 = n % 4
    jz      .L_done

.L_rem_loop:
    mov     (%r10), %rax
    incq    (%r11, %rax, 8)
    add     $8, %r10
    dec     %r9
    jnz     .L_rem_loop

.L_done:
    vzeroupper                     # Clean up AVX state
    ret

.size histogram, .-histogram
