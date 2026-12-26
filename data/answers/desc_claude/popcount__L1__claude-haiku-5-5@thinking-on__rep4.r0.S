# popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: rdi = n, rsi = a, rdx = counts
# Requires AVX2 (allowed). No AVX-512, no calls, no popcnt instruction.

    .section .rodata
    .p2align 5
.Llut:                              # popcount of each nibble, duplicated per 128-bit lane
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lnibmask:
    .rept 32
    .byte 0x0f
    .endr
.Lidx:                              # lane indices for tail mask
    .quad 0, 1, 2, 3

    .text
    .globl popcount
    .type popcount, @function
popcount:
    test    %rdi, %rdi
    jle     .Ldone

    vmovdqu .Llut(%rip), %ymm6      # nibble lookup table
    vmovdqu .Lnibmask(%rip), %ymm7  # 0x0f in every byte
    vpxor   %ymm8, %ymm8, %ymm8     # zero, for vpsadbw

    xor     %ecx, %ecx              # i = 0
    lea     -4(%rdi), %r9           # last valid block start: i <= n-4

# ---- main loop: 4 elements per iteration ----
.Lmain:
    cmp     %r9, %rcx
    jg      .Ltail

    vmovdqu (%rsi,%rcx,8), %ymm0
    vpsrlw  $4, %ymm0, %ymm1
    vpand   %ymm7, %ymm0, %ymm0     # low nibbles
    vpand   %ymm7, %ymm1, %ymm1     # high nibbles
    vpshufb %ymm0, %ymm6, %ymm0
    vpshufb %ymm1, %ymm6, %ymm1
    vpaddb  %ymm1, %ymm0, %ymm0     # per-byte bit counts (0..8)
    vpsadbw %ymm8, %ymm0, %ymm0     # sum bytes into each qword
    vmovdqu %ymm0, (%rdx,%rcx,8)

    add     $4, %rcx
    jmp     .Lmain

# ---- tail: 1 to 3 remaining elements, masked load/store ----
.Ltail:
    cmp     %rdi, %rcx
    jge     .Ldone

    mov     %rdi, %rax
    sub     %rcx, %rax              # r = n - i, in 1..3
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm0
    vmovdqu .Lidx(%rip), %ymm1
    vpcmpgtq %ymm1, %ymm0, %ymm2    # mask lane k set iff r > k

    vpmaskmovq (%rsi,%rcx,8), %ymm2, %ymm3   # masked load (zeros elsewhere)

    vpsrlw  $4, %ymm3, %ymm4
    vpand   %ymm7, %ymm3, %ymm3
    vpand   %ymm7, %ymm4, %ymm4
    vpshufb %ymm3, %ymm6, %ymm3
    vpshufb %ymm4, %ymm6, %ymm4
    vpaddb  %ymm4, %ymm3, %ymm3
    vpsadbw %ymm8, %ymm3, %ymm3

    vpmaskmovq %ymm3, %ymm2, (%rdx,%rcx,8)  # masked store

.Ldone:
    vzeroupper
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
