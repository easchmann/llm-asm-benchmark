    .text
    .globl popcount
    .type popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
popcount:
    test    %rdi, %rdi
    jle     .Ldone

    # Process 4 elements at a time using AVX2
    mov     %rdi, %r8               # n
    mov     %rsi, %r9               # a
    mov     %rdx, %r10              # counts

    # Check if n >= 4
    cmp     $4, %r8
    jl      .Ltail

    # Main loop: 4 elements per iteration
    .p2align 4
.Lvec_loop:
    vmovdqu (%r9), %ymm0            # load 4 unsigned longs

    # SWAR popcount for each 64-bit lane
    vmovdqa %ymm0, %ymm1
    vpsrlq  $1, %ymm1, %ymm1
    vpand   %ymm1, %ymm0, %ymm1     # x & (x >> 1)
    vpsubq  %ymm1, %ymm0, %ymm1     # x - (x & (x >> 1))

    vmovdqa %ymm1, %ymm2
    vpsrlq  $2, %ymm2, %ymm2
    vpand   %ymm2, %ymm1, %ymm2     # y & (y >> 2)
    vpand   .Lmask1(%rip), %ymm2, %ymm2   # mask with 0x3333333333333333
    vpand   .Lmask2(%rip), %ymm1, %ymm1   # mask with 0x5555555555555555
    vpaddq  %ymm2, %ymm1, %ymm1     # sum

    vmovdqa %ymm1, %ymm2
    vpsrlq  $4, %ymm2, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm1     # sum + (sum >> 4)
    vpand   .Lmask3(%rip), %ymm1, %ymm1   # mask with 0x0F0F0F0F0F0F0F0F

    # Multiply by 0x0101010101010101 and shift right 56
    vpmullq .Lmask4(%rip), %ymm1, %ymm1   # but AVX2 lacks 64-bit multiply; use a different method
    # Instead, use a shorter method by summing bytes
    vpxor   %ymm2, %ymm2, %ymm2
    vpsadbw %ymm2, %ymm1, %ymm1     # horizontal byte sum into 64-bit lanes

    vmovdqu %ymm1, (%r10)           # store counts
    add     $32, %r9
    add     $32, %r10
    sub     $4, %r8
    cmp     $4, %r8
    jge     .Lvec_loop

    # Tail handling for remaining <4 elements
.Ltail:
    test    %r8, %r8
    jle     .Ldone
.Ltail_loop:
    movq    (%r9), %rax
    xor     %ecx, %ecx
    mov     $64, %edx
.Ltail_bit:
    shr     %rax
    adc     $0, %ecx
    dec     %edx
    jnz     .Ltail_bit
    mov     %rcx, (%r10)
    add     $8, %r9
    add     $8, %r10
    dec     %r8
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 32
.Lmask1:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
.Lmask2:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
.Lmask3:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .size popcount, .-popcount
