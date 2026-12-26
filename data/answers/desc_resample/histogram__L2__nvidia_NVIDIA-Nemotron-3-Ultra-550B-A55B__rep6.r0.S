.section .text
.globl histogram
.type histogram, @function
histogram:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Save hist base pointer in r9 (caller-saved)
    mov     %rcx, %r9

    # Zero-initialize hist array using AVX2 (256-bit stores, 4 longs per iteration)
    mov     %rdx, %r10            # r10 = nbins (counter)
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = 0

    cmp     $4, %r10
    jl      .zero_remainder

.zero_loop:
    vmovdqu %ymm0, (%r9)          # store 4 zeros (unaligned)
    add     $32, %r9              # advance pointer by 4*8 = 32 bytes
    sub     $4, %r10
    cmp     $4, %r10
    jge     .zero_loop

.zero_remainder:
    test    %r10, %r10
    jz      .zero_done
    xor     %rax, %rax
.zero_scalar_loop:
    mov     %rax, (%r9)
    add     $8, %r9
    dec     %r10
    jnz     .zero_scalar_loop

.zero_done:
    # Restore hist base pointer
    mov     %rcx, %r9

    # Main counting loop
    mov     %rdi, %r8             # r8 = n
    test    %r8, %r8
    jz      .done                 # n >= 1 per spec, but safe

    # Process 4 elements per iteration (unrolled)
    mov     %r8, %rax
    shr     $2, %r8               # r8 = n / 4
    jz      .scalar_loop

.vec_loop:
    # Load 4 data values and increment corresponding bins
    mov     (%rsi), %r11
    incq    (%r9, %r11, 8)
    mov     8(%rsi), %r11
    incq    (%r9, %r11, 8)
    mov     16(%rsi), %r11
    incq    (%r9, %r11, 8)
    mov     24(%rsi), %r11
    incq    (%r9, %r11, 8)

    add     $32, %rsi             # advance data pointer by 4*8 = 32 bytes
    dec     %r8
    jnz     .vec_loop

    # Handle remainder (n % 4)
    mov     %rdi, %r8
    and     $3, %r8
    jz      .done

.scalar_loop:
    mov     (%rsi), %r11
    incq    (%r9, %r11, 8)
    add     $8, %rsi
    dec     %r8
    jnz     .scalar_loop

.done:
    ret
.size histogram, .-histogram
