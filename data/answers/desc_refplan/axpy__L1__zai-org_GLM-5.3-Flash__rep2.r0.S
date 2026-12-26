# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i]  for i in [0, n)
#
# System V AMD64: n = rdi, a = xmm0, x = rsi, y = rdx
# Only caller-saved registers are used; no stack frame needed.

    .text
    .globl  axpy
    .p2align 4
axpy:
    # Broadcast a to all four lanes of ymm0.
    # xmm0 still holds the scalar a for the tail loop.
    vbroadcastsd    ymm0, xmm0

    # rax = n & -4 : number of elements handled by the vector loop
    mov             rax, rdi
    and             rax, -4

    # rcx = element index i
    xor             ecx, ecx

    # Skip vector loop entirely when n < 4
    test            rax, rax
    je              .Lscalar

    # Vector loop: 4 doubles per iteration, unaligned loads/stores
    # (arrays are only guaranteed 8-byte aligned)
.Lvloop:
    vmovupd         ymm1, [rsi + rcx*8]     # ymm1 = x[i..i+3]
    vmulpd          ymm1, ymm1, ymm0        # ymm1 = a * x[i..i+3]
    vmovupd         ymm2, [rdx + rcx*8]     # ymm2 = y[i..i+3]
    vaddpd          ymm2, ymm2, ymm1        # ymm2 = a*x[i..i+3] + y[i..i+3]
    vmovupd         [rdx + rcx*8], ymm2     # y[i..i+3] = result
    add             rcx, 4
    cmp             rcx, rax
    jb              .Lvloop

    # Scalar tail: y[i] = a * x[i] + y[i], one double at a time.
    # Runs 0..3 iterations depending on n mod 4.
    # Pre-tested so it is skipped entirely when n is a multiple of 4.
.Lscalar:
    cmp             rcx, rdi
    jae             .Ldone
.Lsloop:
    vmulsd          xmm1, xmm0, [rsi + rcx*8]
    vaddsd          xmm1, xmm1, [rdx + rcx*8]
    vmovsd          [rdx + rcx*8], xmm1
    inc             rcx
    cmp             rcx, rdi
    jb              .Lsloop

.Ldone:
    vzeroupper
    ret

    # mark stack as non-executable for linkers that require it
    .section        .note.GNU-stack,"",@progbits
