.section .text
.globl histogram
.type histogram, @function

histogram:
    # Arguments:
    #   rdi = n (number of elements)
    #   rsi = data (pointer to input array)
    #   rdx = nbins (number of bins)
    #   rcx = hist (pointer to output histogram array)

    # Zero the histogram array using AVX2 (256-bit stores = 4 x 64-bit zeros per instruction)
    vpxor   %ymm0, %ymm0, %ymm0          # ymm0 = 0
    mov     %rcx, %r8                    # r8 = current hist pointer for zeroing
    mov     %rdx, %rax                   # rax = nbins
    shr     $2, %rax                     # rax = nbins / 4
    test    %rax, %rax
    jz      .Lzero_remainder
.Lzero_vector:
    vmovdqu %ymm0, (%r8)                 # store 4 zeros (32 bytes)
    add     $32, %r8                     # advance by 4 * 8 bytes
    dec     %rax
    jnz     .Lzero_vector
.Lzero_remainder:
    mov     %rdx, %rax
    and     $3, %rax                     # rax = nbins % 4
    test    %rax, %rax
    jz      .Lmain_loop_setup
.Lzero_scalar:
    movq    $0, (%r8)
    add     $8, %r8
    dec     %rax
    jnz     .Lzero_scalar

    # Main histogram loop: process 4 elements per iteration
.Lmain_loop_setup:
    mov     %rdi, %rax                   # rax = n
    shr     $2, %rax                     # rax = n / 4
    test    %rax, %rax
    jz      .Lremainder_setup
.Lmain_loop:
    # Load 4 data elements (scalar loads, 64-bit each)
    mov     (%rsi), %r8
    mov     8(%rsi), %r9
    mov     16(%rsi), %r10
    mov     24(%rsi), %r11
    add     $32, %rsi                    # advance data pointer by 4 * 8 bytes

    # Increment corresponding histogram bins
    incq    (%rcx, %r8, 8)
    incq    (%rcx, %r9, 8)
    incq    (%rcx, %r10, 8)
    incq    (%rcx, %r11, 8)

    dec     %rax
    jnz     .Lmain_loop

    # Handle remaining 0-3 elements
.Lremainder_setup:
    mov     %rdi, %rax
    and     $3, %rax                     # rax = n % 4
    test    %rax, %rax
    jz      .Ldone
.Lremainder_loop:
    mov     (%rsi), %r8
    add     $8, %rsi
    incq    (%rcx, %r8, 8)
    dec     %rax
    jnz     .Lremainder_loop

.Ldone:
    ret

.size histogram, .-histogram
