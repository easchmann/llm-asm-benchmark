    .text
    .globl  popcount
    .type   popcount, @function
# void popcount(long n /* rdi */, const unsigned long *a /* rsi */,
#               long *counts /* rdx */)
#
# Leaf function: only caller-saved registers are used
# (rax, rcx, rdx, rsi, rdi, r8-r11, ymm0-ymm6).
popcount:
    # rax = end_a = a + (n & -4)   (one-past-end of the vector part)
    mov     %rdi, %rax
    and     $-4, %rax
    lea     (%rsi,%rax,8), %rax
    # rcx = n & 3                  (scalar tail element count)
    mov     %edi, %ecx
    and     $3, %ecx
    # Hoisted vector constants
    vmovdqa .Lmask0f(%rip), %ymm4     # 0x0F in every byte
    vmovdqa .Lpoplut(%rip), %ymm5     # nibble popcount LUT (both lanes)
    vpxor   %ymm6, %ymm6, %ymm6       # zero for vpsadbw
    # Pre-test: skip the vector loop entirely when fewer than 4 elements
    cmp     %rax, %rsi
    jae     .Ltail_setup
.Lvec_loop:                           # 4 elements (32 bytes) per iteration
    vmovdqu (%rsi), %ymm0
    vpand   %ymm4, %ymm0, %ymm1       # low nibbles
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm4, %ymm2, %ymm2       # high nibbles
    vpshufb %ymm1, %ymm5, %ymm1       # popcount(low nibble) per byte
    vpshufb %ymm2, %ymm5, %ymm2       # popcount(high nibble) per byte
    vpaddb  %ymm2, %ymm1, %ymm3       # per-byte popcounts (0..8)
    vpsadbw %ymm6, %ymm3, %ymm3       # four 64-bit popcounts (0..64)
    vmovdqu %ymm3, (%rdx)
    add     $32, %rsi
    add     $32, %rdx
    cmp     %rax, %rsi
    jb      .Lvec_loop
.Ltail_setup:
    # SWAR constants (loaded once; at most 3 scalar iterations)
    movabs  $0x5555555555555555, %r8
    movabs  $0x3333333333333333, %r9
    movabs  $0x0F0F0F0F0F0F0F0F, %r10
    movabs  $0x0101010101010101, %r11
    test    %rcx, %rcx
    jz      .Ldone
.Ltail_loop:                          # remaining 0..3 elements, SWAR popcount
    mov     (%rsi), %rax              # x
    mov     %rax, %rdi
    shr     $1, %rdi
    and     %r8, %rdi
    sub     %rdi, %rax                # x -= (x>>1) & 0x5555...
    mov     %rax, %rdi
    and     %r9, %rax
    shr     $2, %rdi
    and     %r9, %rdi
    add     %rdi, %rax                # x = (x & 0x3333) + ((x>>2) & 0x3333)
    mov     %rax, %rdi
    shr     $4, %rdi
    add     %rdi, %rax
    and     %r10, %rax                # x = (x + (x>>4)) & 0x0F0F...
    imul    %r11, %rax                # byte sums accumulate in top byte
    shr     $56, %rax
    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Ltail_loop
.Ldone:
    vzeroupper
    ret
    .size   popcount, .-popcount

    .section .rodata
    .p2align 5
.Lpoplut:                             # popcount(i) for i = 0..15, duplicated
    .quad   0x0302020102010100        #   in both 128-bit lanes (vpshufb is
    .quad   0x0403030203020201        #   per-lane)
    .quad   0x0302020102010100
    .quad   0x0403030203020201
.Lmask0f:                             # 0x0F in all 32 bytes
    .quad   0x0F0F0F0F0F0F0F0F
    .quad   0x0F0F0F0F0F0F0F0F
    .quad   0x0F0F0F0F0F0F0F0F
    .quad   0x0F0F0F0F0F0F0F0F
