.text
.globl popcount
.type popcount, @function
.align 32
popcount:
    # rdi = n (long)
    # rsi = a (const unsigned long *)
    # rdx = counts (long *)

    # If n == 0, nothing to do (problem says n>=1, but safe)
    testq   %rdi, %rdi
    jle     .Ldone

    # Load the popcnt nibble lookup table into ymm8 (both 128-bit lanes identical).
    vmovdqa .Lpopcnt_table(%rip), %xmm8
    vinserti128 $1, %xmm8, %ymm8, %ymm8

    # Constant mask for low nibble (0x0F) in ymm9.
    vmovdqa .Lmask_low(%rip), %ymm9

    # Process 16 elements per iteration (4 ymm registers = 16 qwords).
.Lloop16:
    cmpq    $16, %rdi
    jl      .Lloop4

    # Load 4 ymm vectors (16 qwords)
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1
    vmovdqu 64(%rsi), %ymm2
    vmovdqu 96(%rsi), %ymm3

    # Process each ymm: compute popcount per qword.
    # We'll use ymm4, ymm5 as temporaries.

    # Process ymm0
    vmovdqa %ymm0, %ymm4
    vpand   %ymm9, %ymm4, %ymm4           # low nibbles
    vpsrlq  $4, %ymm0, %ymm5
    vpand   %ymm9, %ymm5, %ymm5           # high nibbles
    vpshufb %ymm8, %ymm4, %ymm4           # popcnt low
    vpshufb %ymm8, %ymm5, %ymm5           # popcnt high
    vpaddb  %ymm5, %ymm4, %ymm4           # popcnt per byte
    vpxor   %ymm5, %ymm5, %ymm5           # zero
    vpsadbw %ymm5, %ymm4, %ymm0           # sum bytes per qword -> ymm0 now has 4 qword counts

    # Process ymm1
    vmovdqa %ymm1, %ymm4
    vpand   %ymm9, %ymm4, %ymm4
    vpsrlq  $4, %ymm1, %ymm5
    vpand   %ymm9, %ymm5, %ymm5
    vpshufb %ymm8, %ymm4, %ymm4
    vpshufb %ymm8, %ymm5, %ymm5
    vpaddb  %ymm5, %ymm4, %ymm4
    vpxor   %ymm5, %ymm5, %ymm5
    vpsadbw %ymm5, %ymm4, %ymm1

    # Process ymm2
    vmovdqa %ymm2, %ymm4
    vpand   %ymm9, %ymm4, %ymm4
    vpsrlq  $4, %ymm2, %ymm5
    vpand   %ymm9, %ymm5, %ymm5
    vpshufb %ymm8, %ymm4, %ymm4
    vpshufb %ymm8, %ymm5, %ymm5
    vpaddb  %ymm5, %ymm4, %ymm4
    vpxor   %ymm5, %ymm5, %ymm5
    vpsadbw %ymm5, %ymm4, %ymm2

    # Process ymm3
    vmovdqa %ymm3, %ymm4
    vpand   %ymm9, %ymm4, %ymm4
    vpsrlq  $4, %ymm3, %ymm5
    vpand   %ymm9, %ymm5, %ymm5
    vpshufb %ymm8, %ymm4, %ymm4
    vpshufb %ymm8, %ymm5, %ymm5
    vpaddb  %ymm5, %ymm4, %ymm4
    vpxor   %ymm5, %ymm5, %ymm5
    vpsadbw %ymm5, %ymm4, %ymm3

    # Store results (each ymm holds 4 contiguous 64-bit counts)
    vmovdqu %ymm0, (%rdx)
    vmovdqu %ymm1, 32(%rdx)
    vmovdqu %ymm2, 64(%rdx)
    vmovdqu %ymm3, 96(%rdx)

    # Advance pointers
    addq    $128, %rsi   # 16 * 8 = 128 bytes
    addq    $128, %rdx
    subq    $16, %rdi
    jmp     .Lloop16

.Lloop4:
    # Process 4 qwords at a time (one ymm)
    cmpq    $4, %rdi
    jl      .Lloop1

    vmovdqu (%rsi), %ymm0
    # Process ymm0
    vmovdqa %ymm0, %ymm4
    vpand   %ymm9, %ymm4, %ymm4
    vpsrlq  $4, %ymm0, %ymm5
    vpand   %ymm9, %ymm5, %ymm5
    vpshufb %ymm8, %ymm4, %ymm4
    vpshufb %ymm8, %ymm5, %ymm5
    vpaddb  %ymm5, %ymm4, %ymm4
    vpxor   %ymm5, %ymm5, %ymm5
    vpsadbw %ymm5, %ymm4, %ymm0
    vmovdqu %ymm0, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jmp     .Lloop4

.Lloop1:
    # Process remaining 1-3 qwords using xmm registers (same algorithm).
    # Extract low 128 bits of table and mask.
    vmovdqa %xmm8, %xmm10   # table
    vmovdqa %xmm9, %xmm11   # mask

.Lscalar_loop:
    testq   %rdi, %rdi
    jz      .Ldone

    # Load one qword into xmm0
    movq    (%rsi), %rax
    vmovq   %rax, %xmm0
    # Process low nibble
    vmovdqa %xmm0, %xmm4
    vpand   %xmm11, %xmm4, %xmm4
    vpsrlq  $4, %xmm0, %xmm5
    vpand   %xmm11, %xmm5, %xmm5
    vpshufb %xmm10, %xmm4, %xmm4
    vpshufb %xmm10, %xmm5, %xmm5
    vpaddb  %xmm5, %xmm4, %xmm4
    vpxor   %xmm5, %xmm5, %xmm5
    vpsadbw %xmm5, %xmm4, %xmm0
    # Result in low 64 bits of xmm0
    vmovq   %xmm0, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.section .rodata
.align 32
.Lpopcnt_table:
    # 16-byte table: popcount of 0..15
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
.Lmask_low:
    .quad 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
