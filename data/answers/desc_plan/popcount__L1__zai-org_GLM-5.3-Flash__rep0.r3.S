# popcount(long n, const unsigned long *a, long *counts)
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
# Pure 128-bit SSE2 vector main loop (4 elements/iteration, two independent
# 2-element chains) + scalar SWAR tail (0..3 elements).
# The previous AVX2/YMM version produced corrupt upper 128-bit lanes in this
# environment, so everything now runs within XMM registers only.

        .text
        .globl  popcount
        .type   popcount, @function

popcount:
        # %rdi = n, %rsi = a, %rdx = counts

        # --- Load vector constants (once) ---
        movdqa  .Lm1(%rip), %xmm4       # 2 lanes of 0x5555555555555555 (M1)
        movdqa  .Lm2(%rip), %xmm5       # 2 lanes of 0x3333333333333333 (M2)
        movdqa  .Lm4(%rip), %xmm6       # 2 lanes of 0x0f0f0f0f0f0f0f0f (M4)
        pxor    %xmm7, %xmm7            # zero (for psadbw)

        # --- Materialize scalar tail constants (once) ---
        movabs  $0x5555555555555555, %r10
        movabs  $0x3333333333333333, %r11
        movabs  $0x0f0f0f0f0f0f0f0f, %rcx
        movabs  $0x0101010101010101, %rax

.Lmain_loop:
        cmp     $4, %rdi
        jb      .Ltail

        # ---------- Chain A: elements a[i+0], a[i+1] ----------
        movdqu  0(%rsi), %xmm0          # load 2 qwords

        movdqa  %xmm0, %xmm1
        psrlq   $1, %xmm1               # x >> 1
        pand    %xmm4, %xmm1            # (x >> 1) & M1
        psubq   %xmm1, %xmm0            # x - ((x>>1)&M1) -> 2-bit fields

        movdqa  %xmm0, %xmm1
        psrlq   $2, %xmm1               # x >> 2
        pand    %xmm5, %xmm1            # (x >> 2) & M2
        pand    %xmm5, %xmm0            # x & M2
        paddq   %xmm1, %xmm0            # 4-bit fields, each 0..4

        movdqa  %xmm0, %xmm1
        psrlq   $4, %xmm1               # y >> 4
        paddq   %xmm1, %xmm0            # y + (y >> 4)
        pand    %xmm6, %xmm0            # & M4 -> each byte = 0..8

        psadbw  %xmm7, %xmm0            # sum 8 bytes per 64-bit half
        movdqu  %xmm0, 0(%rdx)          # counts[i], counts[i+1]

        # ---------- Chain B: elements a[i+2], a[i+3] ----------
        movdqu  16(%rsi), %xmm2         # load 2 qwords

        movdqa  %xmm2, %xmm3
        psrlq   $1, %xmm3
        pand    %xmm4, %xmm3
        psubq   %xmm3, %xmm2

        movdqa  %xmm2, %xmm3
        psrlq   $2, %xmm3
        pand    %xmm5, %xmm3
        pand    %xmm5, %xmm2
        paddq   %xmm3, %xmm2

        movdqa  %xmm2, %xmm3
        psrlq   $4, %xmm3
        paddq   %xmm3, %xmm2
        pand    %xmm6, %xmm2

        psadbw  %xmm7, %xmm2
        movdqu  %xmm2, 16(%rdx)         # counts[i+2], counts[i+3]

        add     $32, %rsi
        add     $32, %rdx
        sub     $4, %rdi
        jmp     .Lmain_loop

.Ltail:
        test    %rdi, %rdi
        jz      .Ldone

        mov     (%rsi), %r8
        mov     %r8, %r9
        shr     $1, %r9
        and     %r10, %r9               # (x >> 1) & M1
        sub     %r9, %r8                # 2-bit fields, each 0..2

        mov     %r8, %r9
        shr     $2, %r9
        and     %r11, %r9               # (x >> 2) & M2
        and     %r11, %r8               # x & M2
        add     %r9, %r8                # 4-bit fields, each 0..4

        mov     %r8, %r9
        shr     $4, %r9
        add     %r9, %r8                # x + (x >> 4)
        and     %rcx, %r8               # & M4 -> each byte = 0..8

        imul    %rax, %r8               # x * 0x0101010101010101
        shr     $56, %r8                # top byte = total bit count (0..64)

        mov     %r8, (%rdx)

        add     $8, %rsi
        add     $8, %rdx
        dec     %rdi
        jnz     .Ltail

.Ldone:
        ret

        .size   popcount, .-popcount

        .section .rodata
        .align  16
.Lm1:
        .quad   0x5555555555555555
        .quad   0x5555555555555555

        .align  16
.Lm2:
        .quad   0x3333333333333333
        .quad   0x3333333333333333

        .align  16
.Lm4:
        .quad   0x0f0f0f0f0f0f0f0f
        .quad   0x0f0f0f0f0f0f0f0f
