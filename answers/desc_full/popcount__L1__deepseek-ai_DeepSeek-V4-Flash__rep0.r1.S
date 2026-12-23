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

    # AVX2: process 4 longs at a time using ymm registers
    # Use nibble lookup table with vpshufb

    # Load the nibble popcount table (16 entries, replicated to 32 bytes)
    lea     .Lpopcnt_table(%rip), %rax
    vmovdqa (%rax), %ymm0          # 32 bytes: each byte = popcount of its index

    # Loop unrolled: process 4 at a time if possible
    mov     %rdi, %r8
    shr     $2, %r8                # r8 = n / 4
    jz      .Lscalar               # if less than 4 elements, go scalar

    .align 16
.Lloop4:
    vmovdqu (%rsi,%rcx,8), %ymm1   # load 4 unsigned longs (32 bytes)
    
    # Process ymm1: 4 qwords, each 8 bytes
    # Extract low nibble (0x0F) for each byte
    vpand   .Lmask_low(%rip), %ymm1, %ymm2
    vpshufb %ymm2, %ymm0, %ymm2    # lookup low nibble counts

    # Extract high nibble: shift right 4 bits, then mask
    vpsrlq  $4, %ymm1, %ymm3
    vpand   .Lmask_low(%rip), %ymm3, %ymm3
    vpshufb %ymm3, %ymm0, %ymm3    # lookup high nibble counts

    # Add per-byte counts
    vpaddb  %ymm2, %ymm3, %ymm2    # per-byte popcounts (0..8)

    # Sum bytes within each 64-bit lane using vpsadbw
    vpxor   %ymm3, %ymm3, %ymm3
    vpsadbw %ymm3, %ymm2, %ymm2    # each qword lane = sum of 8 bytes

    # Store results for 4 qwords
    vmovdqu %ymm2, (%rdx,%rcx,8)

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
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask_low:
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

.size popcount, .Ldone-popcount
