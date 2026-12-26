# popcount(long n, const unsigned long *a, long *counts)
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# AVX2 vector main loop (8 elements/iteration) + scalar SWAR tail (0..7 elements).

        .code64
        .text
        .globl  popcount
        .type   popcount, @function

popcount:
        # rdi = n, rsi = a, rdx = counts

        # --- Load vector constants (once) ---
        vmovdqa ymm4, .Lm1(%rip)      # 8 lanes of 0x5555555555555555
        vmovdqa ymm5, .Lm2(%rip)      # 8 lanes of 0x3333333333333333
        vmovdqa ymm6, .Lm4(%rip)      # 8 lanes of 0x0f0f0f0f0f0f0f0f
        vpxor   ymm7, ymm7, ymm7      # zero (for vpsadbw)

        # --- Materialize scalar tail constants (once) ---
        movabs  r10, 0x5555555555555555
        movabs  r11, 0x3333333333333333
        movabs  rcx, 0x0f0f0f0f0f0f0f0f
        movabs  rax, 0x0101010101010101

.Lmain_loop:
        cmp     rdi, 8
        jb      .Ltail

        # Process 8 qwords at [rsi]
        vmovdqu ymm0, (%rsi)

        vpsrlq  ymm1, ymm0, 1         # x >> 1
        vpand   ymm1, ymm1, ymm4      # (x >> 1) & M1
        vpsubq  ymm0, ymm0, ymm1      # x - ((x >> 1) & M1)   -> 2-bit fields

        vpsrlq  ymm2, ymm0, 2         # x >> 2
        vpand   ymm0, ymm0, ymm5      # x & M2
        vpand   ymm2, ymm2, ymm5      # (x >> 2) & M2
        vpaddq  ymm0, ymm0, ymm2      # 4-bit fields

        vpsrlq  ymm1, ymm0, 4         # x >> 4
        vpaddq  ymm1, ymm1, ymm0      # x + (x >> 4)
        vpand   ymm1, ymm1, ymm6      # & M4 -> each byte = 0..8

        vpsadbw ymm1, ymm1, ymm7      # sum 8 bytes per 64-bit lane
        vmovdqu (%rdx), ymm1

        add     rsi, 64
        add     rdx, 64
        sub     rdi, 8
        jmp     .Lmain_loop

.Ltail:
        test    rdi, rdi
        jz      .Ldone

        mov     r8, (%rsi)
        mov     r9, r8
        shr     r9, 1
        and     r9, r10               # (x >> 1) & M1
        sub     r8, r9                # 2-bit fields

        mov     r9, r8
        shr     r9, 2
        and     r9, r11               # (x >> 2) & M2
        and     r8, r11
        add     r8, r9                # 4-bit fields

        mov     r9, r8
        shr     r9, 4
        add     r8, r9                # x + (x >> 4)
        and     r8, rcx               # & M4 -> each byte = 0..8

        imul    r8, rax               # x * 0x0101010101010101
        shr     r8, 56                # top byte = total bit count

        mov     (%rdx), r8

        add     rsi, 8
        add     rdx, 8
        dec     rdi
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
