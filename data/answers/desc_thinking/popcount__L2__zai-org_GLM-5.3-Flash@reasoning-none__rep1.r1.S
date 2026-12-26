# ---------------------------------------------------------------------------
# void popcount(long n, const unsigned long *a, long *counts)
#
#   counts[i] = popcount(a[i])  for 0 <= i < n
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses only SSE2/AVX/AVX2 (no AVX-512), calls no functions.
#
# Main path: AVX2, 4 elements (32 bytes) per iteration:
#   - per-byte bit counts via vpshufb nibble lookup tables,
#   - vpsadbw against zero sums the 8 bytes of each element; because the
#     vpsadbw byte groups coincide with the qword lanes, each 64-bit lane
#     already contains exactly  counts[i]  (value in bits 15:0, rest 0),
#   - so the vpsadbw result is stored straight to counts[i..i+3].
# Tail (n % 4 elements): scalar SWAR popcount using imul.
#
# Clobbers: rax, rcx, rdx, rsi, rdi, r8-r11, ymm0-ymm2, ymm7-ymm9
# (all caller-saved).
# ---------------------------------------------------------------------------

    .text
    .balign 16
    .globl popcount
    .type popcount, @function

popcount:
    # %rdi = n, %rsi = a, %rdx = counts

    # Constants for the scalar tail loop.
    movabs $0x0101010101010101, %r8     #  h01: *h01 >> 56 slides byte sums up
    movabs $0x5555555555555555, %r9     #  M1
    movabs $0x3333333333333333, %r10    #  M2
    movabs $0x0f0f0f0f0f0f0f0f, %r11    #  M4

    # Constants for the AVX2 loop.
    vmovdqa .Llut(%rip), %ymm8          #  nibble -> #bits-set lookup
    vmovdqa .Lm0f(%rip), %ymm9          #  0x0f in every byte
    vpxor  %ymm7, %ymm7, %ymm7          #  zero (vpsadbw against 0 = sum)

    # Split n into full 4-element groups and a 0..3 element tail.
    mov %rdi, %rcx
    shr $2, %rcx                        #  number of full groups
    and $3, %edi                        #  leftover elements

    test %rcx, %rcx
    jz  .Ltail

.Lloop:                                 #  ---- 4 elements per iteration ----
    vmovdqu (%rsi), %ymm0               #  load a[i..i+3]
    vpand   %ymm9, %ymm0, %ymm1         #  low nibbles of every byte
    vpshufb %ymm1, %ymm8, %ymm1         #  bits in low nibbles
    vpsrlw  $4, %ymm0, %ymm2            #  high nibbles -> low position
    vpand   %ymm9, %ymm2, %ymm2
    vpshufb %ymm2, %ymm8, %ymm2         #  bits in high nibbles
    vpaddb  %ymm2, %ymm1, %ymm0         #  bit count of every byte (<= 8)
                                        #  vpsadbw bytes 8j..8j+7 -> bits
                                        #  15:0 of qword lane j:
                                        #    lane0 = popcount(a[i+0])
                                        #    lane1 = popcount(a[i+1])
                                        #    lane2 = popcount(a[i+2])
                                        #    lane3 = popcount(a[i+3])
    vpsadbw %ymm7, %ymm0, %ymm1         #  exactly counts[i..i+3]
    vmovdqu %ymm1, (%rdx)               #  store all four counts
    add $32, %rsi
    add $32, %rdx
    dec %rcx
    jne .Lloop

.Ltail:
    mov %edi, %ecx
    jrcxz .Ldone                        #  nothing left over
.Ltail_loop:
    mov (%rsi), %rax                    #  x
    mov %rax, %rdi
    shr $1, %rdi
    and %r9, %rdi                       #  (x >> 1) & M1
    sub %rdi, %rax                      #  x -= ...
    mov %rax, %rdi
    and %r10, %rax                      #  x & M2
    shr $2, %rdi
    and %r10, %rdi                      #  (x >> 2) & M2
    add %rdi, %rax                      #  pairwise nibble sums
    mov %rax, %rdi
    shr $4, %rdi
    add %rdi, %rax                      #  x + (x >> 4)
    and %r11, %rax                      #  byte sums (<= 8)
    imul %r8, %rax                      #  * 0x0101010101010101
    shr $56, %rax                       #  popcount(x)
    mov %rax, (%rdx)                    #  counts[i]
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jne .Ltail_loop

.Ldone:
    vzeroupper                          #  leave 256-bit state cleanly
    ret

    .size popcount, . - popcount

# ------------------------------------------------------------------ data ---
    .section .rodata

    .balign 32
.Llut:                                  #  popcount of nibbles 0..15 (x2 lanes)
    .byte 0x00, 0x01, 0x01, 0x02, 0x01, 0x02, 0x02, 0x03
    .byte 0x01, 0x02, 0x02, 0x03, 0x02, 0x03, 0x03, 0x04
    .byte 0x00, 0x01, 0x01, 0x02, 0x01, 0x02, 0x02, 0x03
    .byte 0x01, 0x02, 0x02, 0x03, 0x02, 0x03, 0x03, 0x04

    .balign 32
.Lm0f:
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
