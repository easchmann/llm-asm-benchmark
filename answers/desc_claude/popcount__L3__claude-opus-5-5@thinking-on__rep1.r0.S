    .section .rodata
    .align 32
.Lpopcnt_lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lnibble_mask:
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

    .text
    .globl popcount
    .type popcount, @function
# void popcount(long n, const unsigned long *a, long *counts)
#   rdi = n, rsi = a, rdx = counts
popcount:
    vmovdqu .Lpopcnt_lut(%rip), %ymm2      # nibble popcount table
    vmovdqu .Lnibble_mask(%rip), %ymm3     # 0x0f bytes
    vpxor   %ymm5, %ymm5, %ymm5            # zero for vpsadbw

    xorl    %ecx, %ecx                     # i = 0
    movq    %rdi, %r8
    andq    $-4, %r8                       # n rounded down to multiple of 4
    jz      .Ltail

.Lloop4:
    vmovdqu (%rsi,%rcx,8), %ymm0
    vpand   %ymm3, %ymm0, %ymm1            # low nibbles
    vpsrlw  $4, %ymm0, %ymm0
    vpand   %ymm3, %ymm0, %ymm0            # high nibbles
    vpshufb %ymm1, %ymm2, %ymm1
    vpshufb %ymm0, %ymm2, %ymm0
    vpaddb  %ymm1, %ymm0, %ymm0            # per-byte popcounts
    vpsadbw %ymm5, %ymm0, %ymm0            # sum bytes per 64-bit lane
    vmovdqu %ymm0, (%rdx,%rcx,8)
    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lloop4

.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone
.Ltail_loop:
    vmovq   (%rsi,%rcx,8), %xmm0
    vpand   %xmm3, %xmm0, %xmm1
    vpsrlw  $4, %xmm0, %xmm0
    vpand   %xmm3, %xmm0, %xmm0
    vpshufb %xmm1, %xmm2, %xmm1
    vpshufb %xmm0, %xmm2, %xmm0
    vpaddb  %xmm1, %xmm0, %xmm0
    vpsadbw %xmm5, %xmm0, %xmm0
    vmovq   %xmm0, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
