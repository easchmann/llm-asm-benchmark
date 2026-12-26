# void popcount(long n, const unsigned long *a, long *counts)
# Computes, for each i in [0, n): counts[i] = popcount(a[i]).
#
# Strategy:
#   Main loop (AVX2): process 4 elements (32 bytes) per iteration.
#     - Classic SWAR popcount applied at dword granularity with vpandd /
#       vpsubd / vpaddd, producing the popcount of every *byte* of the
#       vector (dword-wide shifts + masks keep everything per-byte).
#     - vpsadbw against zero then sums the 8 byte-popcounts of each
#       64-bit lane, yielding the (clean, zero-extended 64-bit) popcount
#       of each element directly - no lookup table needed.
#   Tail loop (scalar SWAR): handles the remaining 0..3 elements.
#
# Registers used: caller-saved rax, rcx, r8-r11 and ymm0-ymm6.
# rbx, r12-r15 are only used in the scalar tail and are saved/restored.

    .text
    .globl popcount
    .align 16
popcount:
    # rdi = n, rsi = a, rdx = counts
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %r9               # r9 = a base
    mov     %rdx, %r8               # r8 = counts base
    mov     %rdi, %rax
    shl     $3, %rax                # rax = n * 8 = total bytes of a
    xor     %r10, %r10              # r10 = byte offset into a / counts

    vmovdqa .LM55(%rip), %ymm3      # 0x55 per dword
    vmovdqa .LM33(%rip), %ymm4      # 0x33 per dword
    vmovdqa .LM0F(%rip), %ymm5      # 0x0f per dword
    vpxor   %ymm6, %ymm6, %ymm6     # zero

.Loop32:
    mov     %rax, %rcx
    sub     %r10, %rcx              # bytes remaining
    cmp     $32, %rcx
    jb      .Ltail

    vmovdqu (%r9,%r10), %ymm0       # load 32 bytes (a[i..i+3])

    # x = x - ((x >> 1) & 0x55...) : 2-bit fields hold 2-bit popcounts.
    # (dword-wide shifts/masks keep the computation per-byte, and each
    # byte's result stays in-range, so no cross-byte borrows occur.)
    vpsrld  $1, %ymm0, %ymm1
    vpand   %ymm3, %ymm1, %ymm1
    vpsubd  %ymm1, %ymm0, %ymm0

    # x = (x & 0x33...) + ((x >> 2) & 0x33...) : 4-bit fields (nibbles)
    # hold 4-bit popcounts (0..4).
    vpsrld  $2, %ymm0, %ymm1
    vpand   %ymm4, %ymm1, %ymm1
    vpand   %ymm4, %ymm0, %ymm2
    vpaddd  %ymm1, %ymm2, %ymm0

    # x = (x + (x >> 4)) & 0x0f... : each byte now holds the popcount
    # (0..8) of the corresponding original byte. Nibbles are <= 4 so
    # the add cannot carry across nibbles/bytes incorrectly.
    vpsrld  $4, %ymm0, %ymm1
    vpaddd  %ymm1, %ymm0, %ymm0
    vpand   %ymm5, %ymm0, %ymm0

    # Sum the 8 byte-popcounts of every 64-bit lane:
    # each quadword = popcount of one element.
    vpsadbw %ymm6, %ymm0, %ymm0

    vextracti128 $1, %ymm0, %xmm1   # upper two popcounts (a[i+2], a[i+3])
    vmovq   %xmm2, %r11             # (placeholder removed below)
    vmovq   %xmm0, %r11             # popcount(a[i+0])
    mov     %r11, (%r8,%r10)
    vpextrq $1, %xmm0, %r11         # popcount(a[i+1])
    mov     %r11, 8(%r8,%r10)
    vmovq   %xmm1, %r11             # popcount(a[i+2])
    mov     %r11, 16(%r8,%r10)
    vpextrq $1, %xmm1, %r11         # popcount(a[i+3])
    mov     %r11, 24(%r8,%r10)

    add     $32, %r10
    jmp     .Loop32

# ---- scalar tail: SWAR popcount, 8 bytes at a time ----
.Ltail:
    movabs  $0x5555555555555555, %r12
    movabs  $0x3333333333333333, %r13
    movabs  $0x0f0f0f0f0f0f0f0f, %r14
    movabs  $0x0101010101010101, %r15
1:
    cmp     %rax, %r10
    jae     2f
    mov     (%r9,%r10), %rbx        # x
    mov     %rbx, %rcx
    shr     $1, %rcx
    and     %r12, %rcx
    sub     %rcx, %rbx              # x = x - ((x >> 1) & m1)
    mov     %rbx, %rcx
    shr     $2, %rcx
    and     %r13, %rcx
    and     %r13, %rbx
    add     %rcx, %rbx              # x = (x & m2) + ((x >> 2) & m2)
    mov     %rbx, %rcx
    shr     $4, %rcx
    add     %rcx, %rbx
    and     %r14, %rbx              # x = (x + (x >> 4)) & m4
    imul    %r15, %rbx              # byte sums accumulated in top byte
    shr     $56, %rbx               # popcount
    mov     %rbx, (%r8,%r10)
    add     $8, %r10
    jmp     1b
2:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .section .rodata
    .align 32
.LM55:
    .long 0x55555555, 0x55555555, 0x55555555, 0x55555555
    .long 0x55555555, 0x55555555, 0x55555555, 0x55555555
    .align 32
.LM33:
    .long 0x33333333, 0x33333333, 0x33333333, 0x33333333
    .long 0x33333333, 0x33333333, 0x33333333, 0x33333333
    .align 32
.LM0F:
    .long 0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f
    .long 0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f
