# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: rdi = n, rsi = a, rdx = counts
#
# Vector part: 4 x 64-bit popcounts at a time using 256-bit SWAR (AVX2),
# finishing each 64-bit lane with vpsadbw (sum of bytes -> per-lane total).
# Tail part: scalar 64-bit SWAR (no popcnt instruction needed).

    .text
    .globl popcount
    .type popcount, @function
popcount:
    /* Load vector masks */
    vmovdqu .Lm1(%rip), %ymm4          /* 0x5555... per 64-bit lane */
    vmovdqu .Lm2(%rip), %ymm5          /* 0x3333... per 64-bit lane */
    vmovdqu .Lm4(%rip), %ymm6          /* 0x0f0f... per 64-bit lane */
    vpxor   %xmm7, %xmm7, %xmm7        /* zero (full ymm via VEX) */

    /* Scalar masks for the tail loop */
    movabs $0x5555555555555555, %r8
    movabs $0x3333333333333333, %r9
    movabs $0x0f0f0f0f0f0f0f0f, %r10

    /* Split n: rdi = 4*(n/4) vectorized qword count, rax = n & 3 tail count */
    mov    %rdi, %rax
    and    $3, %rax
    sub    %rax, %rdi

    /* ---- vectorized loop: 4 qwords per iteration ---- */
    xor    %ecx, %ecx                  /* rcx = qword index into a / counts */
.Lvec_loop:
    cmp    %rdi, %rcx
    jae    .Ltail_setup

    vmovdqu (%rsi,%rcx,8), %ymm0

    /* x -= (x >> 1) & 0x5555... */
    vpsrlq $1, %ymm0, %ymm1
    vpand  %ymm4, %ymm1, %ymm1
    vpsubq %ymm1, %ymm0, %ymm0

    /* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) */
    vpsrlq $2, %ymm0, %ymm1
    vpand  %ymm5, %ymm0, %ymm0
    vpand  %ymm5, %ymm1, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0

    /* x = (x + (x >> 4)) & 0x0f0f...  -> one byte count per byte */
    vpsrlq $4, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpand  %ymm6, %ymm0, %ymm0

    /* per 64-bit lane: sum of its 8 bytes = popcount */
    vpsadbw %ymm7, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx,%rcx,8)
    add    $4, %rcx
    jmp    .Lvec_loop

    /* ---- scalar tail loop: 1..3 remaining qwords ---- */
.Ltail_setup:
    mov    %rax, %rdi                  /* rdi = tail counter */
    test   %rdi, %rdi
    je     .Ldone
.Ltail_loop:
    mov    (%rsi,%rcx,8), %rax

    /* x -= (x >> 1) & 0x5555... */
    mov    %rax, %r11
    shr    %r11
    and    %r8, %r11
    sub    %r11, %rax

    /* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) */
    mov    %rax, %r11
    shr    $2, %r11
    and    %r9, %r11
    and    %r9, %rax
    add    %r11, %rax

    /* x = (x + (x >> 4)) & 0x0f0f... */
    mov    %rax, %r11
    shr    $4, %r11
    add    %r11, %rax
    and    %r10, %rax

    /* byte-wise horizontal sum via shifts; every partial stays <= 64,
       so no cross-byte carries occur */
    mov    %rax, %r11
    shr    $8, %r11
    add    %r11, %rax
    mov    %rax, %r11
    shr    $16, %r11
    add    %r11, %rax
    mov    %rax, %r11
    shr    $32, %r11
    add    %r11, %rax
    and    $255, %eax                  /* popcount in low byte */

    mov    %rax, (%rdx,%rcx,8)
    inc    %rcx
    dec    %rdi
    jne    .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size popcount, .-popcount

    .section .rodata
.Lm1: .quad 0x5555555555555555, 0x5555555555555555, 0x5555555555555555, 0x5555555555555555
.Lm2: .quad 0x3333333333333333, 0x3333333333333333, 0x3333333333333333, 0x3333333333333333
.Lm4: .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f

    .section .note.GNU-stack,"",@progbits
