.section .rodata
.align 32
nibble_table:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

.align 32
mask_0f:
    .rept 32
    .byte 0x0F
    .endr

.align 32
byte_popcount:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 1,2,2,3,2,3,3,4,2,3,3,4,3,4,4,5
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 2,3,3,4,3,4,4,5,3,4,4,5,4,5,5,6
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 3,4,4,5,4,5,5,6,4,5,5,6,5,6,6,7
    .byte 4,5,5,6,5,6,6,7,5,6,6,7,6,7,7,8

.section .text
.globl popcount
.type popcount, @function
popcount:
    # RDI = n, RSI = a, RDX = counts
    mov     %rdi, %rcx            # RCX = n
    shr     $2, %rcx              # RCX = n / 4 (vector loop count)
    mov     %rdi, %r8
    and     $3, %r8               # R8 = n % 4 (scalar loop count)

    # Load constants into YMM registers
    vmovdqu nibble_table(%rip), %ymm1   # nibble popcount lookup table (32 bytes)
    vmovdqu mask_0f(%rip), %ymm2        # 0x0F mask (32 bytes)
    vpxor   %ymm3, %ymm3, %ymm3         # zero vector

    test    %rcx, %rcx
    jz      .Lscalar_loop

.Lvector_loop:
    vmovdqu (%rsi), %ymm0           # load 4 x unsigned long (32 bytes)
    vmovdqu %ymm0, %ymm4            # copy for high nibble extraction

    # low nibbles
    vpand   %ymm2, %ymm0, %ymm0     # mask low 4 bits of each byte

    # high nibbles: shift each 32-bit dword right by 4 to move high nibble to low nibble per byte
    vpsrld  $4, %ymm4, %ymm4        # shift 32-bit words right by 4
    vpand   %ymm2, %ymm4, %ymm4     # isolate high nibbles (now in low 4 bits)

    # lookup popcount for each nibble (mask in ymm1, indices in ymm0/ymm4)
    vpshufb %ymm1, %ymm0, %ymm0     # low nibbles
    vpshufb %ymm1, %ymm4, %ymm4     # high nibbles

    vpaddb  %ymm4, %ymm0, %ymm0     # sum low+high nibble popcounts per byte (0..8)
    vpsadbw %ymm3, %ymm0, %ymm0     # horizontal sum of 8 bytes per 64-bit lane -> 4 x 64-bit results

    vmovdqu %ymm0, (%rdx)           # store 4 x long

    add     $32, %rsi               # advance a pointer by 32 bytes (4 elements)
    add     $32, %rdx               # advance counts pointer by 32 bytes
    dec     %rcx
    jnz     .Lvector_loop

.Lscalar_loop:
    test    %r8, %r8
    jz      .Ldone

.Lscalar_iter:
    mov     (%rsi), %r9             # load 64-bit value
    xor     %eax, %eax              # popcount accumulator (32-bit)

    # unrolled byte-wise popcount using 256-byte lookup table
    mov     %r9, %r10
    and     $0xFF, %r10
    movzbl  byte_popcount(%r10), %ecx
    add     %ecx, %eax

    shr     $8, %r9
    mov     %r9, %r10
    and     $0xFF, %r10
    movzbl  byte_popcount(%r10), %ecx
    add     %ecx, %eax

    shr     $8, %r9
    mov     %r9, %r10
    and     $0xFF, %r10
    movzbl  byte_popcount(%r10), %ecx
    add     %ecx, %eax

    shr     $8, %r9
    mov     %r9, %r10
    and     $0xFF, %r10
    movzbl  byte_popcount(%r10), %ecx
    add     %ecx, %eax

    shr     $8, %r9
    mov     %r9, %r10
    and     $0xFF, %r10
    movzbl  byte_popcount(%r10), %ecx
    add     %ecx, %eax

    shr     $8, %r9
    mov     %r9, %r10
    and     $0xFF, %r10
    movzbl  byte_popcount(%r10), %ecx
    add     %ecx, %eax

    shr     $8, %r9
    mov     %r9, %r10
    and     $0xFF, %r10
    movzbl  byte_popcount(%r10), %ecx
    add     %ecx, %eax

    shr     $8, %r9
    mov     %r9, %r10
    and     $0xFF, %r10
    movzbl  byte_popcount(%r10), %ecx
    add     %ecx, %eax

    mov     %rax, (%rdx)            # store popcount result (zero-extended to 64-bit)

    add     $8, %rsi                # advance a pointer by 8 bytes
    add     $8, %rdx                # advance counts pointer by 8 bytes
    dec     %r8
    jnz     .Lscalar_iter

.Ldone:
    vzeroupper                      # clear upper YMM state for ABI compatibility
    ret

.size popcount, .-popcount
