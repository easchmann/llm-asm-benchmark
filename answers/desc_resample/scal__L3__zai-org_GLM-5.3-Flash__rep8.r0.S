# void scal(long n, double a, double *x)
# rdi = n (>= 1), xmm0 = a, rsi = x
# Multiplies each of the n doubles in x by a, in place.

    .text
    .globl scal
    .type  scal, @function
scal:
    # Broadcast the scalar a into all four lanes of a ymm register.
    # vbroadcastsd with an xmm register source requires AVX2, which is allowed.
    vbroadcastsd    %xmm0, %ymm0

    # Number of elements that can be processed 4 at a time.
    movq    %rdi, %rcx
    andq    $-4, %rcx               # rcx = n & ~3 (multiple of 4 elements)

    leaq    (%rsi, %rcx, 8), %rdx   # rdx = x + (n & ~3) : end of vectorized part
    leaq    (%rsi, %rdi, 8), %r8    # r8 = x + n              : end of array

.Lvec_loop:
    cmpq    %rdx, %rsi
    je      .Ltail
    vmovupd (%rsi), %ymm1           # unaligned load of 4 doubles
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    jmp     .Lvec_loop

.Ltail:
    # Handle the remaining 0..3 elements one at a time (scalar SSE math
    # encoded via AVX instructions, no alignment assumptions needed).
    cmpq    %r8, %rdx
    je      .Ldone
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)
    addq    $8, %rdx
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
