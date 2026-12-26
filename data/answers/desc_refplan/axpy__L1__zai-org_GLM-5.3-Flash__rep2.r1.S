# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i]  for i in [0, n)
#
# System V AMD64: n = rdi, a = xmm0, x = rsi, y = rdx
# Only caller-saved registers are used; no stack frame needed.

    .text
    .globl  axpy
    .p2align 4
axpy:
    # Broadcast a to all four lanes of ymm0 (AVX2 form).
    # Low lane of ymm0 still holds the scalar a for the tail loop.
    vbroadcastsd    %xmm0, %ymm0

    # rax = n & -4 : number of elements handled by the vector loop
    mov             %rdi, %rax
    and             $-4, %rax

    # rcx = element index i
    xor             %ecx, %ecx

    # Skip vector loop entirely when n < 4
    test            %rax, %rax
    je              .Lscalar

    # Vector loop: 4 doubles per iteration, unaligned loads/stores
    # (arrays are only guaranteed 8-byte aligned)
.Lvloop:
    vmovupd         (%rsi,%rcx,8), %ymm1    # ymm1 = x[i..i+3]
    vmulpd          %ymm0, %ymm1, %ymm1     # ymm1 = a * x[i..i+3]
    vmovupd         (%rdx,%rcx,8), %ymm2    # ymm2 = y[i..i+3]
    vaddpd          %ymm1, %ymm2, %ymm2     # ymm2 = a*x[i..i+3] + y[i..i+3]
    vmovupd         %ymm2, (%rdx,%rcx,8)    # y[i..i+3] = result
    add             $4, %rcx
    cmp             %rax, %rcx
    jb              .Lvloop

    # Scalar tail: y[i] = a * x[i] + y[i], one double at a time.
    # Runs 0..3 iterations depending on n mod 4.
    # Pre-tested so it is skipped entirely when n is a multiple of 4.
.Lscalar:
    cmp             %rdi, %rcx
    jae             .Ldone
.Lsloop:
    vmulsd          (%rsi,%rcx,8), %xmm0, %xmm1
    vaddsd          (%rdx,%rcx,8), %xmm1, %xmm1
    vmovsd          %xmm1, (%rdx,%rcx,8)
    inc             %rcx
    cmp             %rdi, %rcx
    jb              .Lsloop

.Ldone:
    vzeroupper
    ret

    # mark stack as non-executable for linkers that require it
    .section        .note.GNU-stack,"",@progbits
