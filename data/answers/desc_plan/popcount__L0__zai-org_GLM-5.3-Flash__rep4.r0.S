# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n (>= 1), rsi = a, rdx = counts
# Vectorizes 4 qwords/iteration with AVX2 (vpshufb nibble lookup + vpsadbw),
# scalar clear-lowest-set-bit loop for the remainder.

        .text
        .globl popcount
        .type popcount, @function
        .align 16
popcount:
        movq    %rsi, %r8
        movq    %rdx, %r9

        # rcx = number of elements covered by the vector part (n & ~3)
        movq    %rdi, %rcx
        andq    $-4, %rcx
        # r10d = tail element count (n & 3)
        movl    %edi, %r10d
        andl    $3, %r10d

        vmovdqa .Lpopcnt_tbl(%rip), %ymm1      # nibble popcount LUT (both lanes)
        vmovdqa .Lconst_f(%rip), %ymm2         # 0x0F in every byte
        vpxor   %ymm3, %ymm3, %ymm3            # zero

        # vector loop: process floor(n/4) blocks of 4 elements
        testq   %rcx, %rcx
        jz      .Ltail
.Lvloop:
        vmovdqu (%r8), %ymm0                   # 4 input qwords

        vpand   %ymm2, %ymm0, %ymm5            # low nibble of each byte
        vpshufb %ymm5, %ymm1, %ymm4            # lookup -> per-byte low-nibble counts

        vpsrlw  $4, %ymm0, %ymm5               # move high nibble down
        vpand   %ymm2, %ymm5, %ymm5            # keep only that nibble
        vpshufb %ymm5, %ymm1, %ymm5            # lookup -> per-byte high-nibble counts

        vpaddb  %ymm5, %ymm4, %ymm4            # per-byte popcounts (max 8)
        vpsadbw %ymm3, %ymm4, %ymm6            # sum 8 bytes per 64-bit lane (max 64)

        vmovdqu %ymm6, (%r9)                   # store 4 counts

        addq    $32, %r8
        addq    $32, %r9
        subq    $4, %rcx
        jnz     .Lvloop

.Ltail:
        testl   %r10d, %r10d
        jz      .Ldone
.Ltail_loop:
        movq    (%r8), %r11                    # v = a[i] (64-bit)
        xorl    %ecx, %ecx                     # c = 0
        testq   %r11, %r11
        jz      .Lstore
.Linner:
        leaq    -1(%r11), %rax                 # rax = v - 1
        andq    %rax, %r11                     # v &= v - 1 (sets ZF on result, not on the AND)
        leaq    1(%rcx), %rcx                  # c++ (lea preserves ZF)
        jne     .Linner
.Lstore:
        movq    %rcx, (%r9)                    # counts[i] = c
        addq    $8, %r8
        addq    $8, %r9
        decl    %r10d
        jnz     .Ltail_loop

.Ldone:
        vzeroupper
        ret
.Lfunc_end:
        .size popcount, .Lfunc_end - popcount

        .section .rodata
        .align 32
.Lpopcnt_tbl:
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
        .align 32
.Lconst_f:
        .long 0x0F0F0F0F, 0x0F0F0F0F, 0x0F0F0F0F, 0x0F0F0F0F
        .long 0x0F0F0F0F, 0x0F0F0F0F, 0x0F0F0F0F, 0x0F0F0F0F
