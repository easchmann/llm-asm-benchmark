.section .rodata
.align 32
k55:
    .quad 0x5555555555555555, 0x5555555555555555, 0x5555555555555555, 0x5555555555555555
k33:
    .quad 0x3333333333333333, 0x3333333333333333, 0x3333333333333333, 0x3333333333333333
k0F:
    .quad 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
k0101:
    .quad 0x0101010101010101, 0x0101010101010101, 0x0101010101010101, 0x0101010101010101

.section .text
.globl popcount
.type popcount, @function
popcount:
    # RDI = n (long)
    # RSI = a (const unsigned long*)
    # RDX = counts (long*)

    # Vector loop count = n / 4
    mov %rdi, %r8
    shr $2, %r8
    jz .L_scalar_loop

    # Load constants into YMM registers
    vmovdqa k55(%rip), %ymm3
    vmovdqa k33(%rip), %ymm4
    vmovdqa k0F(%rip), %ymm5
    vmovdqa k0101(%rip), %ymm6

.L_vector_loop:
    # Load 4 x uint64 (32 bytes)
    vmovdqu (%rsi), %ymm0

    # SWAR popcount for 64-bit integers
    # Step 1: v - ((v >> 1) & 0x5555...)
    vmovdqa %ymm0, %ymm1
    vpsrlq $1, %ymm1, %ymm1
    vpand %ymm3, %ymm1, %ymm1
    vpsubq %ymm1, %ymm0, %ymm0

    # Step 2: (v & 0x3333...) + ((v >> 2) & 0x3333...)
    vmovdqa %ymm0, %ymm1
    vpsrlq $2, %ymm1, %ymm1
    vpand %ymm4, %ymm0, %ymm0
    vpand %ymm4, %ymm1, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0

    # Step 3: (v + (v >> 4)) & 0x0F0F...
    vmovdqa %ymm0, %ymm1
    vpsrlq $4, %ymm1, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpand %ymm5, %ymm0, %ymm0

    # Step 4: (v * 0x0101...) >> 56
    vpmullq %ymm6, %ymm0, %ymm0
    vpsrlq $56, %ymm0, %ymm0

    # Store 4 x long (32 bytes)
    vmovdqu %ymm0, (%rdx)

    # Advance pointers
    add $32, %rsi
    add $32, %rdx

    # Decrement loop counter
    dec %r8
    jnz .L_vector_loop

    # Handle remainder (n % 4)
    and $3, %rdi
    jz .L_done

.L_scalar_loop:
    mov (%rsi), %rax
    popcnt %rax, %rax
    mov %rax, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %rdi
    jnz .L_scalar_loop

.L_done:
    vzeroupper
    ret
