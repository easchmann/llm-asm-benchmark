    .text
    .globl dot
    .type dot, @function
    .p2align 4

dot:
    # rdi = n, rsi = x, rdx = y
    # Return double in xmm0

    # Initialize accumulator to 0.0
    xorpd   %xmm0, %xmm0

    # Check if n is 0 (though spec says n >= 1, but be safe)
    test    %rdi, %rdi
    je      .Lret

    # Save pointers and count in caller-saved registers
    mov     %rsi, %r8    # r8 = x pointer
    mov     %rdx, %r9    # r9 = y pointer
    mov     %rdi, %rcx   # rcx = n

    # Calculate number of 4-element groups
    mov     %rcx, %r10
    shrq    $2, %r10     # r10 = n / 4 (number of 4-double groups)

.Lvec_loop:
    test    %r10, %r10
    je      .Lremainder

    # Load 4 doubles from x and y
    movupd  (%r8), %xmm1
    movupd  (%r9), %xmm2

    # Multiply element-wise: xmm1 = x[0..3] * y[0..3]
    mulpd   %xmm2, %xmm1

    # Add to accumulator
    addpd   %xmm1, %xmm0

    # Advance pointers by 32 bytes (4 doubles * 8 bytes)
    addq    $32, %r8
    addq    $32, %r9

    decq    %r10
    jmp     .Lvec_loop

.Lremainder:
    # Handle remaining n % 4 elements (0 to 3)
    mov     %rcx, %r11
    andq    $3, %r11     # r11 = n % 4

.Lrem_loop:
    test    %r11, %r11
    je      .Lret

    # Load one double from x and y
    movsd   (%r8), %xmm1
    movsd   (%r9), %xmm2

    # Multiply and add to accumulator
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    # Advance pointers by 8 bytes
    addq    $8, %r8
    addq    $8, %r9

    decq    %r11
    jmp     .Lrem_loop

.Lret:
    ret

    .size dot, .-dot
