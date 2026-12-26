# void popcount(long n, const unsigned long *a, long *counts)
# Computes, for each i in [0, n): counts[i] = popcount(a[i]).
#
# Strategy:
#   Main loop (AVX2): process 4 elements (32 bytes) per iteration.
#     - vpshufb with a nibble-popcount LUT gives popcount of every byte.
#     - vpsadbw against zero sums the 8 byte-popcounts of each 64-bit
#       lane, yielding the popcount of each 64-bit element.
#   Tail loop (scalar SWAR): handles the remaining 0..3 elements.
#
# Registers used: caller-saved rax, rcx, r8-r11 and xmm/ymm regs.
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

    vmovdqa .Lmask0f(%rip), %ymm4   # 0x0f per byte
    vmovdqa .Llut(%rip), %ymm3      # popcount LUT for nibbles 0..15
    vpxor   %ymm6, %ymm6, %ymm6     # zero

.Lloop32:
    mov     %rax, %rcx
    sub     %r10, %rcx              # bytes remaining
    cmp     $32, %rcx
    jb      .Ltail

    vmovdqu (%r9,%r10), %ymm0       # load 32 bytes (a[i..i+3])
    vpand   %ymm4, %ymm0, %ymm2     # low nibble of each byte
    vpsrlw  $4, %ymm0, %ymm1
    vpand   %ymm4, %ymm1, %ymm1     # high nibble of each byte
    vpshufb %ymm3, %ymm2, %ymm2     # popcount of low nibbles
    vpshufb %ymm3, %ymm1, %ymm1     # popcount of high nibbles
    vpaddb  %ymm1, %ymm2, %ymm2     # popcount of each byte
    vpsadbw %ymm6, %ymm2, %ymm2     # per-64-bit-lane byte sums = popcounts

    vextracti128 $1, %ymm2, %xmm1   # upper two popcounts
    vmovq   %xmm2, %r11             # popcount(a[i+0])
    mov     %r11, (%r8,%r10)
    vpextrq $1, %xmm2, %r11         # popcount(a[i+1])
    mov     %r11, 8(%r8,%r10)
    vmovq   %xmm1, %r11             # popcount(a[i+2])
    mov     %r11, 16(%r8,%r10)
    vpextrq $1, %xmm1, %r11         # popcount(a[i+3])
    mov     %r11, 24(%r8,%r10)

    add     $32, %r10
    jmp     .Lloop32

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
.Lmask0f:
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .align 32
.Llut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
