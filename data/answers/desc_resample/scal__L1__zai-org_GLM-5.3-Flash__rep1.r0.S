# void scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi

    .text
    .globl scal
    .align 16
scal:
    # Broadcast scalar multiplier a to all lanes of ymm0 (AVX)
    vbroadcastsd %xmm0, %ymm0

    # r8 = n - (n % 4): number of elements handled by the vector loop
    movq  %rdi, %r8
    andq  $-4,  %r8

    # rcx = n % 4: number of remaining elements for the scalar tail
    movq  %rdi, %rcx
    subq  %r8,  %rcx

    # r9 = x, runs over the vectorized part
    movq  %rsi, %r9

    # rdx = x + n_vec: start of the scalar tail
    leaq  (%rsi,%r8,8), %rdx

    # Vector main loop: 4 doubles per iteration (AVX, unaligned safe)
    testq %r8, %r8
    je    .Ltail_check
.Lvec_loop:
    vmulpd (%r9), %ymm0, %ymm1
    vmovupd %ymm1, (%r9)
    addq  $32, %r9
    subq  $4,  %r8
    jne   .Lvec_loop

.Ltail_check:
    # Scalar tail loop: remaining 0..3 elements
    testq %rcx, %rcx
    je    .Ldone
.Ltail_loop:
    vmulsd (%rdx), %xmm0, %xmm1
    vmovsd %xmm1, (%rdx)
    addq  $8,  %rdx
    decq  %rcx
    jne   .Ltail_loop

.Ldone:
    ret

#if defined(__ELF__)
    .section .note.GNU-stack,"",@progbits
#endif
