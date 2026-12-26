    .text
    .globl popcount
    .type popcount, @function

popcount:
    # rdi = n
    # rsi = a
    # rdx = counts

    test    %rdi, %rdi
    jle     .Ldone                 # if n <= 0, return

    xor     %ecx, %ecx             # i = 0

    # AVX2: we'll process 4 longs at a time using ymm registers
    # The popcount for each 64-bit lane: use vpshufb for look-up table

    # Load the nibble popcount table (16 entries, 0-15)
    lea     .Lpopcnt_table(%rip), %rax
    vmovdqa (%rax), %ymm0          # 16 nibble counts, replicated across lanes (32 bytes)

    # Loop unrolled: process 4 at a time if possible
    mov     %rdi, %r8
    shr     $2, %r8                # r8 = n / 4
    jz      .Lscalar               # if less than 4 elements, go scalar

    .align 16
.Lloop4:
    vmovdqu (%rsi,%rcx,8), %ymm1   # load 4 unsigned longs (bytes 0..31)
    vmovdqu 16(%rsi,%rcx,8), %ymm2 # load next 16 bytes (the remaining part of 4 longs)

    # We'll need to compute popcount for each 64-bit lane.
    # Method: for each 64-bit lane, shift and mask nibbles, use LUT, then sum.

    # Step 1: For each byte, extract low and high nibble count.
    # We'll work with bytes rather than qwords, easier with AVX2.

    vpxor   %ymm3, %ymm3, %ymm3   # zero accumulator (holds partial sums)

    # Process each of the 32 bytes: use vpshufb with the table
    # We'll need to arrange the data: first 32 bytes → 4 qwords
    # For each byte: low nibble = byte & 0x0F, high nibble = (byte >> 4) & 0x0F
    # Then sum.

    # Low nibble extraction:
    vpand   .Lmask_low(%rip), %ymm1, %ymm4
    vpshufb %ymm4, %ymm0, %ymm4    # lookup low nibble counts

    # High nibble extraction: shift right 4, mask
    vpsrlq  $4, %ymm1, %ymm5
    vpand   .Lmask_low(%rip), %ymm5, %ymm5
    vpshufb %ymm5, %ymm0, %ymm5

    vpaddb  %ymm4, %ymm5, %ymm4   # per-byte counts (0..8)

    # Now sum per-byte counts to get per-qword totals
    # We have 32 bytes (4 qwords). Use vpsadbw to sum bytes into qwords.
    vpxor   %ymm5, %ymm5, %ymm5
    vpsadbw %ymm5, %ymm4, %ymm4   # results: each 64-bit lane contains sum of bytes in that qword

    # Now add to accumulator
    vpaddq  %ymm4, %ymm3, %ymm3

    # Also process the second load (ymm2)
    vpand   .Lmask_low(%rip), %ymm2, %ymm6
    vpshufb %ymm6, %ymm0, %ymm6
    vpsrlq  $4, %ymm2, %ymm7
    vpand   .Lmask_low(%rip), %ymm7, %ymm7
    vpshufb %ymm7, %ymm0, %ymm7
    vpaddb  %ymm6, %ymm7, %ymm6
    vpxor   %ymm7, %ymm7, %ymm7
    vpsadbw %ymm7, %ymm6, %ymm6
    vpaddq  %ymm6, %ymm3, %ymm3   # acc = sums for 4 qwords

    # Store to counts
    vmovdqu %ymm3, (%rdx,%rcx,8)

    add     $4, %ecx
    dec     %r8
    jnz     .Lloop4

.Lscalar:
    # Remaining elements (n % 4)
    mov     %rdi, %r8
    and     $3, %r8
    jz      .Ldone

.Lloop1:
    movq    (%rsi,%rcx,8), %rax
    popcnt  %rax, %rax
    movq    %rax, (%rdx,%rcx,8)
    inc     %ecx
    dec     %r8
    jnz     .Lloop1

.Ldone:
    ret

    .section .rodata
    .align 32
.Lpopcnt_table:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    # replicate to fill 32 bytes (we need 32 bytes for vmovdqa)
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask_low:
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

    .size popcount, .-popcount
