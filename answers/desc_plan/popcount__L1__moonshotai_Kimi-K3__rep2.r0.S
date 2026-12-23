    .text
    .globl  popcount
    .type   popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
#   rdi = n, rsi = a, rdx = counts
#
# Core loop: nibble-LUT popcount (vpshufb) + vpsadbw, 4 elements / iter.
# Tail (n % 4 elements): scalar SWAR popcount, 1 element / iter.

popcount:
    movq    %rdi, %r8
    andq    $-4, %r8                    # r8 = main_end = n & ~3

    vmovdqu .LLUT(%rip), %ymm15         # popcount(nibble) table, both lanes
    vmovdqu .LMASK0F(%rip), %ymm14      # 0x0f in every byte
    vpxor   %xmm13, %xmm13, %xmm13      # zero vector for vpsadbw

    xorl    %ecx, %ecx                  # rcx = i = 0
    cmpq    %r8, %rcx
    jae     .Ltail_setup                # fewer than 4 elements: skip main loop

    .p2align 4
.Lmain_loop:
    vmovdqu (%rsi,%rcx,8), %ymm0        # load a[i..i+3]
    vpsrlw  $4, %ymm0, %ymm1            # high nibble in low bits of each byte...
    vpand   %ymm14, %ymm1, %ymm1        #   (masking removes cross-byte bits)
    vpand   %ymm14, %ymm0, %ymm0        # low nibbles
    vpshufb %ymm0, %ymm15, %ymm0        # popcount of each low nibble
    vpshufb %ymm1, %ymm15, %ymm1        # popcount of each high nibble
    vpaddb  %ymm1, %ymm0, %ymm0         # per-byte popcounts (0..8)
    vpsadbw %ymm13, %ymm0, %ymm0        # per-qword sums (0..64), lane order kept
    vmovdqu %ymm0, (%rdx,%rcx,8)        # store counts[i..i+3]
    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lmain_loop

.Ltail_setup:
    movabsq $0x5555555555555555, %r9
    movabsq $0x3333333333333333, %r10
    movabsq $0x0f0f0f0f0f0f0f0f, %r11
    jmp     .Ltail_test

    .p2align 4
.Ltail_loop:
    movq    (%rsi,%rcx,8), %rax         # x = a[i]
    movq    %rax, %r8
    shrq    $1, %r8
    andq    %r9, %r8
    subq    %r8, %rax                   # x -= (x >> 1) & 0x5555...
    movq    %rax, %r8
    shrq    $2, %r8
    andq    %r10, %rax
    andq    %r10, %r8
    addq    %r8, %rax                   # x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    andq    %r11, %rax                  # x = (x + (x >> 4)) & 0x0f0f...
    movabsq $0x0101010101010101, %r8
    imulq   %r8, %rax                   # total lands in the top byte
    shrq    $56, %rax                   # result 0..64, zero-extended
    movq    %rax, (%rdx,%rcx,8)         # counts[i] = popcount(a[i])
    incq    %rcx
.Ltail_test:
    cmpq    %rdi, %rcx
    jb      .Ltail_loop

    vzeroupper
    ret
    .size   popcount, .-popcount

    .section .rodata
    .p2align 5
.LLUT:                                  # popcounts of 0..15, duplicated per lane
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.LMASK0F:
    .fill   32,1,0x0f

    .section .note.GNU-stack,"",@progbits
