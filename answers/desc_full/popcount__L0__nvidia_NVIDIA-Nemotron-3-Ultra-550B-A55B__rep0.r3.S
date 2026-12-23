.section .rodata
.align 16
k55:
    .quad 0x5555555555555555, 0x5555555555555555
k33:
    .quad 0x3333333333333333, 0x3333333333333333
k0F:
    .quad 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F

.section .text
.globl popcount
.type popcount, @function
popcount:
    # RDI = n (long)
    # RSI = a (const unsigned long*)
    # RDX = counts (long*)

    # Vector loop count = n / 2
    mov %rdi, %rcx
    shr $1, %rcx
    jz .L_scalar_loop

    # Load constants into XMM registers
    vmovdqa k55(%rip), %xmm3
    vmovdqa k33(%rip), %xmm4
    vmovdqa k0F(%rip), %xmm5
    vpxor %xmm6, %xmm6, %xmm6          # zero register

.L_vector_loop:
    # Load 2 x uint64 (16 bytes)
    vmovdqu (%rsi), %xmm0

    # SWAR popcount for 64-bit integers (two lanes in parallel)
    # Step 1: v - ((v >> 1) & 0x5555...)
    vmovdqa %xmm0, %xmm1
    vpsrlq $1, %xmm1, %xmm1
    vpand %xmm3, %xmm1, %xmm1
    vpsubq %xmm1, %xmm0, %xmm0

    # Step 2: (v & 0x3333...) + ((v >> 2) & 0x3333...)
    vmovdqa %xmm0, %xmm1
    vpsrlq $2, %xmm1, %xmm1
    vpand %xmm4, %xmm0, %xmm0
    vpand %xmm4, %xmm1, %xmm1
    vpaddq %xmm1, %xmm0, %xmm0

    # Step 3: (v + (v >> 4)) & 0x0F0F...
    vmovdqa %xmm0, %xmm1
    vpsrlq $4, %xmm1, %xmm1
    vpaddq %xmm1, %xmm0, %xmm0
    vpand %xmm5, %xmm0, %xmm0

    # Sum bytes in each 64-bit lane (psadbw against zero)
    # Results: 16-bit counts in bits 0-15 and 64-79
    vpsadbw %xmm6, %xmm0, %xmm0

    # Expand two 16-bit counts to two 64-bit integers
    vpsrldq $8, %xmm0, %xmm1      # move high 64-bit lane to low 64 bits
    vpunpcklwd %xmm6, %xmm0, %xmm0 # zero-extend low lane to 32-bit
    vpunpcklwd %xmm6, %xmm1, %xmm1 # zero-extend high lane (now in low) to 32-bit
    vpunpckldq %xmm1, %xmm0, %xmm0 # interleave to form two 64-bit results

    # Store 2 x long (16 bytes)
    vmovdqu %xmm0, (%rdx)

    # Advance pointers
    add $16, %rsi
    add $16, %rdx

    # Decrement loop counter
    dec %rcx
    jnz .L_vector_loop

    # Handle remainder (n % 2)
    and $1, %rdi
    jz .L_done

.L_scalar_loop:
    mov (%rsi), %rax
    popcnt %rax, %rax
    mov %rax, (%rdx)

.L_done:
    vzeroupper
    ret
