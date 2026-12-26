# ---------------------------------------------------------------------------
# void popcount(long n, const unsigned long *a, long *counts)
#
# System V ABI, x86-64:   %rdi = n, %rsi = a, %rdx = counts
# computes: counts[i] = popcount(a[i])   for 0 <= i < n
#
# Main path (AVX2): 4 elements (32 bytes) per iteration.
#   popcount(byte) = lut[byte & 0x0f] + lut[byte >> 4]     (vpshufb nibble LUT)
#   popcount(qword-element) = sum of its 8 byte-counts     (vpsadbw vs. zero)
# Tail path: last n%4 elements handled one at a time with scalar SWAR popcount.
#
# Uses only AVX/AVX2 encodings (no legacy SSE, no AVX-512).
# ---------------------------------------------------------------------------

        .text
        .globl  popcount
        .type   popcount, @function
popcount:
        mov     %rdi, %rax
        and     $3, %rdi                # %rdi = n % 4      (tail items)
        shr     $2, %rax                # %rax = n / 4      (vector chunks)
        test    %rax, %rax
        je      .Ltail

        vmovdqa .Lmask0f(%rip), %ymm3   # 0x0f in every byte
        vmovdqa .Lnibtab(%rip), %ymm4   # nibble popcount LUT (duplicated per lane)
        vpxor   %ymm5, %ymm5, %ymm5     # zero vector

.Lloop:                                 # ---- 4 elements per iteration ----
        vmovdqu (%rsi), %ymm0           # load 4 array elements
        vpsrlw  $4, %ymm0, %ymm1        # per-byte high nibble (pre-shifted)
        vpand   %ymm3, %ymm0, %ymm2     # per-byte low nibble
        vpand   %ymm3, %ymm1, %ymm1     # finish per-byte high nibble
        vpshufb %ymm2, %ymm4, %ymm2     # lut[low nibble] per byte
        vpshufb %ymm1, %ymm4, %ymm1     # lut[high nibble] per byte
        vpaddb  %ymm1, %ymm2, %ymm2     # popcount per byte
        vpsadbw %ymm5, %ymm2, %ymm0     # sum 8 byte-counts per 64-bit group -> popcount of each element
        vmovdqu %ymm0, (%rdx)           # store 4 counts
        add     $32, %rsi
        add     $32, %rdx
        dec     %rax
        jne     .Lloop

.Ltail:                                 # ---- 0..3 remaining elements ----
        test    %rdi, %rdi
        je      .Ldone
        movabsq $0x5555555555555555, %r10
        movabsq $0x3333333333333333, %r11
        movabsq $0x0f0f0f0f0f0f0f0f, %r9
        movabsq $0x0101010101010101, %r8
.Ltail_loop:
        mov     (%rsi), %rax
        mov     %rax, %rcx
        shr     $1, %rcx
        and     %r10, %rcx
        sub     %rcx, %rax              # popcount per 2-bit field
        mov     %rax, %rcx
        shr     $2, %rcx
        and     %r11, %rax
        and     %r11, %rcx
        add     %rcx, %rax              # popcount per nibble
        mov     %rax, %rcx
        shr     $4, %rcx
        add     %rcx, %rax
        and     %r9, %rax               # popcount per byte
        imul    %r8, %rax               # horizontal sum of bytes into low byte
        shr     $56, %rax
        mov     %rax, (%rdx)            # counts[i]
        add     $8, %rsi
        add     $8, %rdx
        dec     %rdi
        jne     .Ltail_loop

.Ldone:
        vzeroupper
        ret
        .size   popcount, .-popcount

        .section .rodata
        .balign 32
.Lmask0f:
        .long   0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f
        .long   0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f
        .balign 32
.Lnibtab:                               # popcount of nibbles 0..15, x2 for both lanes
        .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
        .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

        .section .note.GNU-stack,"",@progbits
