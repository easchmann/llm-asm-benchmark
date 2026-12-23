.section .rodata
.align 16
popcount_lut:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.align 16
mask_0f:
    .byte 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15

.section .text
.globl popcount
.type popcount, @function
popcount:
    # Load constants
    vmovdqu popcount_lut(%rip), %xmm2     # LUT: popcount of 0..15
    vmovdqu mask_0f(%rip), %xmm3          # Mask to isolate low nibble (0x0F)
    vpxor   %xmm4, %xmm4, %xmm4           # Zero vector for VPSADBW

    # Main vector loop: process 2 elements (16 bytes) per iteration while n >= 2
    cmpq    $2, %rdi
    jl      .Lremainder                   # If n < 2, skip to remainder handling

.Lmain_loop:
    vmovdqu (%rsi), %xmm0                 # Load 2 x unsigned long (16 bytes)
    vmovdqa %xmm0, %xmm1                  # Copy for low-nibble processing
    vpand   %xmm3, %xmm1, %xmm1           # Isolate low nibbles (0..15)
    vpshufb %xmm1, %xmm2, %xmm1           # Lookup popcount of low nibbles (LUT in xmm2)

    vpsrlq  $4, %xmm0, %xmm0              # Shift right 4 -> high nibbles in low 4 bits
    vpand   %xmm3, %xmm0, %xmm0           # Isolate high nibbles
    vpshufb %xmm0, %xmm2, %xmm0           # Lookup popcount of high nibbles

    vpaddb  %xmm0, %xmm1, %xmm1           # Sum low + high = popcount per byte (0..8)
    vpsadbw %xmm4, %xmm1, %xmm1           # Sum bytes -> two 64-bit popcounts
    vmovdqu %xmm1, (%rdx)                 # Store 2 x long (16 bytes)

    addq    $16, %rsi                     # Advance input pointer
    addq    $16, %rdx                     # Advance output pointer
    subq    $2, %rdi                      # Decrement element counter by 2
    cmpq    $2, %rdi
    jge     .Lmain_loop                   # Continue while at least 2 elements remain

.Lremainder:
    testq   %rdi, %rdi
    jz      .Ldone                        # If n == 0, we are done

    # Process single remaining element (n == 1)
    vmovq   (%rsi), %xmm0                 # Load 1 x unsigned long (8 bytes), zero-extend
    vmovdqa %xmm0, %xmm1
    vpand   %xmm3, %xmm1, %xmm1
    vpshufb %xmm1, %xmm2, %xmm1
    vpsrlq  $4, %xmm0, %xmm0
    vpand   %xmm3, %xmm0, %xmm0
    vpshufb %xmm0, %xmm2, %xmm0
    vpaddb  %xmm0, %xmm1, %xmm1
    vpsadbw %xmm4, %xmm1, %xmm1           # Low 64 bits = popcount, high 64 bits = 0
    vmovq   %xmm1, (%rdx)                 # Store low 64 bits (1 x long)

.Ldone:
    ret
.size popcount, .-popcount
