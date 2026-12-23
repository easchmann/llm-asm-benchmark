# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i]
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi, y -> rdx

    .text
    .globl axpy
    .type  axpy, @function
axpy:
    # Broadcast the scalar multiplier to all lanes of a YMM register ONCE.
    vbroadcastsd    %xmm0, %ymm0

    # Main vector loop: 4 doubles per iteration, unaligned accesses
    # (alignment of x and y is not guaranteed).
    cmpq            $4, %rdi
    jb              .Lscalar

.Lvec:
    vmovupd         (%rsi), %ymm1
    vmulpd          %ymm0, %ymm1, %ymm1
    vaddpd          (%rdx), %ymm1, %ymm1
    vmovupd         %ymm1, (%rdx)
    addq            $32, %rsi
    addq            $32, %rdx
    subq            $4, %rdi
    cmpq            $4, %rdi
    jae             .Lvec

.Lscalar:
    # Scalar remainder loop: handles n % 4 leftover elements.
    # Elements already processed are skipped because x/y pointers
    # have advanced past them.
    testq           %rdi, %rdi
    jle             .Ldone

.Ltail:
    vmovsd          (%rsi), %xmm1
    vmulsd          %xmm0, %xmm1, %xmm1
    vaddsd          (%rdx), %xmm1, %xmm1
    vmovsd          %xmm1, (%rdx)
    addq            $8, %rsi
    addq            $8, %rdx
    decq            %rdi
    jne             .Ltail

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
