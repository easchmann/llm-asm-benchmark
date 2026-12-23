# void popcount(long n, const unsigned long *a, long *counts)
#
# x86-64 Linux, System V ABI, GNU as (AT&T syntax).
# Uses AVX2 for blocks of 4 qwords (SWAR popcount + vpsadbw horizontal sum),
# scalar clear-lowest-set-bit loop for the 0-3 element tail.
# No AVX-512, no function calls, no stack frame (leaf function).

        .text
        .globl  popcount
        .p2align 4
popcount:
        # rdi = n, rsi = a, rdx = counts

        # n < 4: skip vector setup and vector loop entirely
        cmp     $4, %rdi
        jl      .Ltail

        # Load SWAR masks (m1 = bits at 0,2,4...; m2 = 0,4,8...; m4 = 0,8,16...)
        vmovdqa .Lm1(%rip), %ymm1
        vmovdqa .Lm2(%rip), %ymm2
        vmovdqa .Lm4(%rip), %ymm3
        # Zero vector for vpsadbw
        vpxor   %ymm4, %ymm4, %ymm4

.Lvloop:
        vmovdqu (%rsi), %ymm0               # 4 elements: a[i..i+3]

        # x = x - ((x >> 1) & m1)
        # -> every 2-bit field holds popcount of that bit pair (0..2)
        vpsrlq  $1, %ymm0, %ymm5
        vpand   %ymm1, %ymm5, %ymm5
        vpsubq  %ymm5, %ymm0, %ymm0

        # x = (x & m2) + ((x >> 2) & m2)
        # -> every 4-bit nibble holds popcount of that nibble (0..4)
        vpand   %ymm2, %ymm0, %ymm5
        vpsrlq  $2, %ymm0, %ymm6
        vpand   %ymm2, %ymm6, %ymm6
        vpaddq  %ymm6, %ymm5, %ymm5

        # x = (x + (x >> 4)) & m4
        # -> every byte holds popcount of its own byte (0..8)
        vpsrlq  $4, %ymm5, %ymm6
        vpaddq  %ymm5, %ymm6, %ymm6
        vpand   %ymm3, %ymm6, %ymm0

        # Horizontal byte sum per qword: qword j = popcount(a[i+j]) (0..64)
        vpsadbw %ymm4, %ymm0, %ymm0

        vmovdqu %ymm0, (%rdx)               # counts[i..i+3] = results

        add     $32, %rsi
        add     $32, %rdx
        sub     $4, %rdi
        cmp     $4, %rdi
        jge     .Lvloop

.Ltail:
        # Handle remaining rdi = n mod 4 elements (0..3) scalarily:
        # while (v) { v &= v - 1; c++; }
        test    %rdi, %rdi
        jz      .Ldone

.Ltail_loop:
        mov     (%rsi), %rax                # v = a[i]
        xor     %ecx, %ecx                  # c = 0
        test    %rax, %rax
        jz      .Ltail_store
.Linner:
        lea     -1(%rax), %r9               # r9 = v - 1
        and     %r9, %rax                   # v &= v - 1 (clears lowest set bit)
        inc     %rcx                        # c++
        test    %rax, %rax
        jnz     .Linner
.Ltail_store:
        mov     %rcx, (%rdx)                # counts[i] = c

        add     $8, %rsi
        add     $8, %rdx
        dec     %rdi
        jnz     .Ltail_loop

.Ldone:
        vzeroupper
        ret

        .section .rodata
        .align  32
.Lm1:
        .quad   0x5555555555555555
        .quad   0x5555555555555555
        .quad   0x5555555555555555
        .quad   0x5555555555555555
        .align  32
.Lm2:
        .quad   0x3333333333333333
        .quad   0x3333333333333333
        .quad   0x3333333333333333
        .quad   0x3333333333333333
        .align  32
.Lm4:
        .quad   0x0f0f0f0f0f0f0f0f
        .quad   0x0f0f0f0f0f0f0f0f
        .quad   0x0f0f0f0f0f0f0f0f
        .quad   0x0f0f0f0f0f0f0f0f
