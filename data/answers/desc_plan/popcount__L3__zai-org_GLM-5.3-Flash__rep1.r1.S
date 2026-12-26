# popcount(long n, const unsigned long *a, long *counts)
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
#
# For each of the n unsigned 64-bit values in a, compute the number of set
# bits and store the count into the corresponding element of counts.
#
# Vector part: AVX2, 4 qwords (32 bytes) per iteration, using the classic
# SWAR byte-popcount algorithm expressed with word-granularity shifts plus
# byte masks (SSE2 semantics in VEX encodings), reduced per qword with
# vpsadbw.  Scalar tail: the 64-bit POPCNT instruction (SSE4.2/POPCONT
# feature, not AVX-512, not a call).
#
# Only caller-saved registers (rax, rcx, rdx, rsi, rdi, r8, r9) and only
# ymm0-ymm7 are used, so no register save/restore is needed.

    .text
    .globl  popcount
    .type   popcount, @function
    .align  16
popcount:
    # %rdi = n, %rsi = a, %rdx = counts

    # %rcx = n & -4        (element count handled by the vector loop)
    mov     %rdi, %rcx
    and     $-4, %rcx

    # %r9 = a + 8*(n & ~3) (one-past-the-end of the vector-covered range)
    lea     (%rsi,%rcx,8), %r9

    # Load constants and set up scratch once, before the loop.
    vmovdqa .Lc55(%rip), %ymm0          # byte mask 0x55 repeated
    vmovdqa .Lc33(%rip), %ymm1          # byte mask 0x33 repeated
    vmovdqa .Lc0f(%rip), %ymm2          # byte mask 0x0f repeated
    vpxor   %ymm3, %ymm3, %ymm3         # zero (psadbw sum operand)

.Lvec_loop:
    cmp     %r9, %rsi
    jae     .LtailPrep

    vmovdqu (%rsi), %ymm4               # load 4 elements

    # Step 1: per-byte count of bit pairs: b - ((b>>1) & 0x55)
    vpsrlw  $1, %ymm4, %ymm5            # word shift; boundary bit lands on bit 7
    vpand   %ymm0, %ymm5, %ymm5         # ... and is cleared by the 0x55 mask
    vpsubb  %ymm5, %ymm4, %ymm6         # parallel byte subtract, no borrows

    # Step 2: combine nibbles: ((x & 0x33) + ((x >> 2) & 0x33))
    vpsrlw  $2, %ymm6, %ymm5            # boundary bits land on bits 6,7
    vpand   %ymm1, %ymm5, %ymm5         # ... cleared by the 0x33 mask
    vpand   %ymm1, %ymm6, %ymm7
    vpaddb  %ymm5, %ymm7, %ymm6         # nibble sums, each <= 4

    # Step 3: combine bits within nibble: ((x + (x >> 4)) & 0x0f)
    vpsrlw  $4, %ymm6, %ymm5            # boundary bit lands on bit 4
    vpaddb  %ymm5, %ymm6, %ymm6         # no carry out (counts <= 8)
    vpand   %ymm2, %ymm6, %ymm6         # each byte now = popcount of the byte

    # Step 4: sum the 8 bytes of each qword -> per-element popcount
    vpsadbw %ymm3, %ymm6, %ymm4         # qword lane i = byte-popcount sum

    vmovdqu %ymm4, (%rdx)               # store 4 counts

    add     $32, %rsi
    add     $32, %rdx
    jmp     .Lvec_loop

.LtailPrep:
    # remaining elements = n - (n & ~3) = n & 3
    mov     %rdi, %rcx
    and     $3, %rcx
    test    %rcx, %rcx
    jz      .Ldone

.Ltail:                                 # handle 1 element per iteration
    mov     (%rsi), %rax
    popcnt  %rax, %rax                 # 64-bit popcount (POPCNT feature)
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Ltail

.Ldone:
    vzeroupper
    ret
.Lendofpopcount:
    .size   popcount, .Lendofpopcount-popcount

# ---------------------------------------------------------------------------
# Constants: three 32-byte-aligned masks, each byte pattern repeated 32 times.
# ---------------------------------------------------------------------------
    .section .rodata
    .align 32
.Lc55:
    .quad 0x5555555555555555, 0x5555555555555555
    .quad 0x5555555555555555, 0x5555555555555555
.Lc33:
    .quad 0x3333333333333333, 0x3333333333333333
    .quad 0x3333333333333333, 0x3333333333333333
.Lc0f:
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
