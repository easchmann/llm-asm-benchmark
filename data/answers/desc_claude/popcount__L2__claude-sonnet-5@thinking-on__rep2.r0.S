# popcount: count set bits of each element of a[] into counts[]
# void popcount(long n, const unsigned long *a, long *counts);
#   rdi = n, rsi = a, rdx = counts

.section .rodata
.align 32
m1_const:
    .quad 0x5555555555555555, 0x5555555555555555, 0x5555555555555555, 0x5555555555555555
.align 32
m2_const:
    .quad 0x3333333333333333, 0x3333333333333333, 0x3333333333333333, 0x3333333333333333
.align 32
m4_const:
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f

.text
.globl popcount
.type popcount,@function

popcount:
    # rdi = n, rsi = a, rdx = counts
    test %rdi, %rdi
    jle  .Ldone

    vmovdqa m1_const(%rip), %ymm0
    vmovdqa m2_const(%rip), %ymm1
    vmovdqa m4_const(%rip), %ymm2
    vpxor   %ymm3, %ymm3, %ymm3        # zero vector

    xor     %r8, %r8                   # r8 = index i
    mov     %rdi, %r9
    and     $-4, %r9                   # r9 = n rounded down to multiple of 4

.Lvec_loop:
    cmp     %r9, %r8
    jge     .Lscalar_loop

    vmovdqu (%rsi,%r8,8), %ymm4        # load 4 x uint64

    # v = v - ((v >> 1) & m1)
    vpsrlq  $1, %ymm4, %ymm5
    vpand   %ymm0, %ymm5, %ymm5
    vpsubq  %ymm5, %ymm4, %ymm4

    # v = (v & m2) + ((v >> 2) & m2)
    vpsrlq  $2, %ymm4, %ymm5
    vpand   %ymm1, %ymm4, %ymm4
    vpand   %ymm1, %ymm5, %ymm5
    vpaddq  %ymm5, %ymm4, %ymm4

    # v = (v + (v >> 4)) & m4   -- each byte now holds popcount of that byte
    vpsrlq  $4, %ymm4, %ymm5
    vpaddq  %ymm5, %ymm4, %ymm4
    vpand   %ymm2, %ymm4, %ymm4

    # sum bytes within each 8-byte lane via sum-of-absolute-differences vs 0
    vpsadbw %ymm3, %ymm4, %ymm4

    vmovdqu %ymm4, (%rdx,%r8,8)

    add     $4, %r8
    jmp     .Lvec_loop

.Lscalar_loop:
    cmp     %rdi, %r8
    jge     .Ldone2

    mov     (%rsi,%r8,8), %rax

    mov     %rax, %r10
    shr     $1, %r10
    movabs  $0x5555555555555555, %r11
    and     %r11, %r10
    sub     %r10, %rax

    movabs  $0x3333333333333333, %r11
    mov     %rax, %r10
    shr     $2, %r10
    and     %r11, %rax
    and     %r11, %r10
    add     %r10, %rax

    mov     %rax, %r10
    shr     $4, %r10
    add     %r10, %rax
    movabs  $0x0f0f0f0f0f0f0f0f, %r11
    and     %r11, %rax

    movabs  $0x0101010101010101, %r11
    imul    %r11, %rax
    shr     $56, %rax

    mov     %rax, (%rdx,%r8,8)

    inc     %r8
    jmp     .Lscalar_loop

.Ldone2:
.Ldone:
    vzeroupper
    ret

.size popcount, .-popcount
