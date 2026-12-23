# popcount(long n, const unsigned long *a, long *counts)
# GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
#
# For each of the n unsigned 64-bit values in a, compute the number of set
# bits and store the count into the corresponding element of counts.
#
# Vector part: AVX2, 4 qwords (32 bytes) per iteration, using the classic
# SWAR byte-popcount algorithm expressed with word-granularity shifts plus
# byte masks (SSE2 semantics in VEX encodings), reduced per qword with
# vpsadbw.  Scalar tail: the 64-bit POPCNT instruction (SSE4.2/POPCNT,
# not AVX-512, not a call).
#
# Only caller-saved registers (rax, rcx, rdx, rsi, rdi, r8, r9) and only
# ymm0-ymm7 are used, so no register save/restore is needed.

    .text
    .globl  popcount
    .type   popcount, @function
    .align  16
popcount:
    # rdi = n, rsi = a, rdx = counts

    # rcx = n & -4          (number of elements handled by the vector loop)
    mov     rcx, rdi
    and     rcx, -4

    # r9 = a + 8*(n & ~3)   (one-past-the-end of the vector-covered range)
    lea     r9, [rsi + rcx*8]

    # Load constants and set up scratch once, before the loop.
    vmovdqa ymm0, [rip + .Lc55]         # byte mask 0x55 repeated
    vmovdqa ymm1, [rip + .Lc33]         # byte mask 0x33 repeated
    vmovdqa ymm2, [rip + .Lc0f]         # byte mask 0x0f repeated
    vpxor   ymm3, ymm3, ymm3            # zero (subtract/sum operand, psadbw)

.Lvec_loop:
    cmp     rsi, r9
    jae     .Ltail Prep

    vmovdqu ymm4, [rsi]                 # load 4 elements

    # Step 1: per-byte count of bit pairs: b - ((b>>1) & 0x55)
    vpsrlw  ymm5, ymm4, 1               # word shift; boundary bit lands on bit 7
    vpand   ymm5, ymm5, ymm0            # ... and is cleared by the 0x55 mask
    vpsubb  ymm6, ymm4, ymm5            # parallel byte subtract, no borrows

    # Step 2: combine nibbles: ((x & 0x33) + ((x >> 2) & 0x33))
    vpsrlw  ymm5, ymm6, 2               # boundary bits land on bits 6,7
    vpand   ymm5, ymm5, ymm1            # ... cleared by the 0x33 mask
    vpand   ymm7, ymm6, ymm1
    vpaddb  ymm6, ymm7, ymm5            # nibble sums, each <= 4

    # Step 3: combine bits within nibble: ((x + (x >> 4)) & 0x0f)
    vpsrlw  ymm5, ymm6, 4               # boundary bit lands on bit 4
    vpaddb  ymm6, ymm6, ymm5            # no carry out (counts <= 8)
    vpand   ymm6, ymm6, ymm2            # each byte now = popcount of the byte

    # Step 4: sum the 8 bytes of each qword -> per-element popcount
    vpsadbw ymm4, ymm6, ymm3            # qword lane i = byte-popcount sum

    vmovdqu [rdx], ymm4                 # store 4 counts

    add     rsi, 32
    add     rdx, 32
    jmp     .Lvec_loop

.LtailPrep:
    # rcx has n & -4 from before; remaining elements = n - (n & ~3) = n & 3
    mov     rcx, rdi
    and     rcx, 3
    test    rcx, rcx
    jz      .Ldone

.Ltail:                                 # handle 1 element per iteration
    mov     rax, [rsi]
    popcnt rax, rax                    # 64-bit popcount (POPCNT feature)
    mov     [rdx], rax
    add     rsi, 8
    add     rdx, 8
    dec     rcx
    jnz     .Ltail

.Ldone:
    vzeroupper
    ret
.Lendofpopcount:
    .size   popcount, .Lendofpopcount - popcount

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
