# void popcount(long n, const unsigned long *a, long *counts)
#
# GNU assembler, AT&T syntax, x86-64 System V.
#
# Bitsliced SWAR popcount (Hacker's Delight vertical algorithm) on YMM
# registers, 4 x 64-bit words per register.  Finished off with vpsadbw,
# which sums the per-byte popcount nibble-blocks into one 64-bit lane.
# No POPCNT, no AVX-512, no calls.
#
# Register usage:
#   %rdi - remaining element count (destructive)
#   %rsi - read cursor into a        (destructive)
#   %rdx - write cursor into counts  (destructive)
#   %ymm0-3 - data words
#   %ymm4   - 0x5555...
#   %ymm5   - 0x3333...
#   %ymm6   - 0x0f0f...
#   %ymm7   - zero
#   %ymm8   - scratch
#   %rax,%rcx,%r8-%r11 - scalar tail helpers
#
# Note on the SWAR chain: the nibble stage must be
#     v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
# masking v first is mandatory (the unmasked form v + ((v>>2)&m2)
# double-counts the high 2-bit field of each nibble).

    .text
    .globl  popcount
    .type   popcount, @function
    .align  16

# --- per-256-bit-register SWAR popcount chain (result = 4 x long popcounts)
.macro PC_Y r
    vpsrlq  $1, \r, %ymm8            # t = v >> 1
    vpand   %ymm4, %ymm8, %ymm8      # t &= 0x5555...
    vpsubq  %ymm8, \r, \r            # v -= t          (2-bit fields)
    vpsrlq  $2, \r, %ymm8            # t = v >> 2
    vpand   %ymm5, %ymm8, %ymm8      # t &= 0x3333...
    vpand   %ymm5, \r, \r            # v &= 0x3333...
    vpaddq  %ymm8, \r, \r            # v += t          (4-bit fields)
    vpsrlq  $4, \r, %ymm8            # t = v >> 4
    vpaddq  %ymm8, \r, \r            # v += t
    vpand   %ymm6, \r, \r            # v &= 0x0f0f...  (per-byte counts)
    vpsadbw %ymm7, \r, \r            # per-64-bit-lane horizontal byte sum
.endm

popcount:
    vpxor   %ymm7, %ymm7, %ymm7
    vmovdqa .Lc555(%rip), %ymm4
    vmovdqa .Lc333(%rip), %ymm5
    vmovdqa .Lc0f(%rip),  %ymm6

    # ---------------- main loop: 16 elements (4 YMM) per iteration ------
    cmpq    $16, %rdi
    jb      .Ltail1
.Lmain_loop:
    vmovdqu (%rsi),  %ymm0
    vmovdqu 32(%rsi), %ymm1
    vmovdqu 64(%rsi), %ymm2
    vmovdqu 96(%rsi), %ymm3

    PC_Y    %ymm0
    PC_Y    %ymm1
    PC_Y    %ymm2
    PC_Y    %ymm3

    vmovdqu %ymm0, (%rdx)
    vmovdqu %ymm1, 32(%rdx)
    vmovdqu %ymm2, 64(%rdx)
    vmovdqu %ymm3, 96(%rdx)

    addq    $128, %rsi
    addq    $128, %rdx
    subq    $16, %rdi
    cmpq    $16, %rdi
    jae     .Lmain_loop

    # ---------------- tail-1 loop: 4 elements (1 YMM) per iteration -----
.Ltail1:
    cmpq    $4, %rdi
    jb      .Ltail2_setup
.Ltail1_loop:
    vmovdqu (%rsi), %ymm0
    PC_Y    %ymm0
    vmovdqu %ymm0, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Ltail1_loop

    # ---------------- tail-2 loop: scalar, last 0..3 elements -----------
.Ltail2_setup:
    testq   %rdi, %rdi
    je      .Ldone
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movabsq $0x0101010101010101, %r11
.Ltail2_loop:
    movq    (%rsi), %rax
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r8, %rcx
    subq    %rcx, %rax              # 2-bit fields

    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r9, %rcx
    andq    %r9, %rax
    addq    %rcx, %rax              # 4-bit fields

    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r10, %rax              # per-byte counts

    imulq   %r11, %rax              # sum bytes
    shrq    $56, %rax

    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rdi
    jne     .Ltail2_loop

.Ldone:
    vzeroupper
    ret
.Lend_popcount:
    .size   popcount, .Lend_popcount - popcount

# ---------------- constant pool (256-bit masks) --------------------------
    .section .rodata
    .align 32
.Lc555:
    .quad   0x5555555555555555
    .quad   0x5555555555555555
    .quad   0x5555555555555555
    .quad   0x5555555555555555
    .align 32
.Lc333:
    .quad   0x3333333333333333
    .quad   0x3333333333333333
    .quad   0x3333333333333333
    .quad   0x3333333333333333
    .align 32
.Lc0f:
    .quad   0x0f0f0f0f0f0f0f0f
    .quad   0x0f0f0f0f0f0f0f0f
    .quad   0x0f0f0f0f0f0f0f0f
    .quad   0x0f0f0f0f0f0f0f0f
