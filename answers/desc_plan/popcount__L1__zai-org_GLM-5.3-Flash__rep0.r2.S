# popcount(long n, const unsigned long *a, long *counts)
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# AVX2 vector main loop (8 elements/iteration) + scalar SWAR tail (0..7 elements).

        .text
        .globl  popcount
        .type   popcount, @function

popcount:
        # %rdi = n, %rsi = a, %rdx = counts

        # --- Load vector constants (once) ---
        vmovdqa .Lm1(%rip), %ymm4      # 8 lanes of 0x5555555555555555
        vmovdqa .Lm2(%rip), %ymm5      # 8 lanes of 0x3333333333333333
        vmovdqa .Lm4(%rip), %ymm6      # 8 lanes of 0x0f0f0f0f0f0f0f0f
        vpxor   %ymm7, %ymm7, %ymm7    # zero (for vpsadbw)

        # --- Materialize scalar tail constants (once) ---
        movabs  $0x5555555555555555, %r10
        movabs  $0x3333333333333333, %r11
        movabs  $0x0f0f0f0f0f0f0f0f, %rcx
        movabs  $0x0101010101010101, %rax

.Lmain_loop:
        cmp     $8, %rdi
        jb      .Ltail

        # Process 8 qwords at [%rsi]
        vmovdqu (%rsi), %ymm0

        vpsrlq  $1, %ymm0, %ymm1       # x >> 1
        vpand   %ymm4, %ymm1, %ymm1    # (x >> 1) & M1
        vpsubq  %ymm1, %ymm0, %ymm0    # x - ((x >> 1) & M1)  -> 2-bit fields

        vpsrlq  $2, %ymm0, %ymm2       # x >> 2
        vpand   %ymm5, %ymm0, %ymm0    # x & M2
        vpand   %ymm5, %ymm2, %ymm2    # (x >> 2) & M2
        vpaddq  %ymm2, %ymm0, %ymm0    # 4-bit fields, each 0..4

        vpsrlq  $4, %ymm0, %ymm1       # x >> 4
        vpaddq  %ymm0, %ymm1, %ymm1    # x + (x >> 4)
        vpand   %ymm6, %ymm1, %ymm1    # & M4 -> each byte = 0..8

        vpsadbw %ymm7, %ymm1, %ymm1    # sum 8 bytes per 64-bit lane
        vmovdqu %ymm1, (%rdx)

        add     $64, %rsi
        add     $64, %rdx
        sub     $8, %rdi
        jmp     .Lmain_loop

.Ltail:
        test    %rdi, %rdi
        jz      .Ldone

        mov     (%rsi), %r8
        mov     %r8, %r9
        shr     $1, %r9
        and     %r10, %r9              # (x >> 1) & M1
        sub     %r9, %r8               # 2-bit fields, each 0..2

        mov     %r8, %r9
        shr     $2, %r9
        and     %r11, %r9              # (x >> 2) & M2
        and     %r11, %r8              # x & M2
        add     %r9, %r8               # 4-bit fields, each 0..4

        mov     %r8, %r9
        shr     $4, %r9
        add     %r9, %r8               # x + (x >> 4)
        and     %rcx, %r8              # & M4 -> each byte = 0..8

        imul    %rax, %r8              # x * 0x0101010101010101
        shr     $56, %r8               # top byte = total bit count (0..64)

        mov     %r8, (%rdx)

        add     $8, %rsi
        add     $8, %rdx
        dec     %rdi
        jnz     .Ltail

.Ldone:
        vzeroupper
        ret

        .size   popcount, .-popcount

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
