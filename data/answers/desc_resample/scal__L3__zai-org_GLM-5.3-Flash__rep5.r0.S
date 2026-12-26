# void scal(long n, double a, double *x)
# Multiplies every element of x by a, in place.
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# n   -> %rdi  (>= 1)
# a   -> %xmm0 (low 64 bits)
# x   -> %rsi

    .text
    .globl  scal
    .type   scal, @function
scal:
    # Broadcast scalar a to all lanes of %ymm1.
    # (%xmm1 also holds a in its low lane for the scalar tail.)
    vbroadcastsd    %xmm0, %ymm1

    # Number of full 4-element vector iterations.
    movq    %rdi, %r8           # r8 = n
    andq    $-4, %r8            # r8 = n & ~3  (multiple of 4)
    xorl    %eax, %eax          # i = 0

.Lvec_loop:
    cmpq    %r8, %rax
    jae     .Ltail
    vmovupd (%rsi,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    jmp     .Lvec_loop

.Ltail:
    # Handle the remaining 0..3 elements scalar-wise.
    cmpq    %rdi, %rax
    jae     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    incq    %rax
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal
