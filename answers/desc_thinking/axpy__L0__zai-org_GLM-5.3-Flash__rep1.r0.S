    .text
    .globl axpy
    .type axpy, @function

# void axpy(long n, double a, const double *x, double *y)
# System V ABI (x86-64 Linux):
#   rdi   = n
#   xmm0  = a
#   rsi   = x
#   rdx   = y
#
# Computes: for i in [0, n): y[i] = a * x[i] + y[i]

axpy:
    # Broadcast the scalar 'a' to all lanes of %ymm0.
    # Done via memory so only AVX1 instructions are needed for the broadcast.
    # This is a leaf function, so we may safely use the 128-byte red zone
    # below %rsp for the temporary copy of 'a'.
    vmovsd      %xmm0, -16(%rsp)
    vbroadcastsd -16(%rsp), %ymm0

.Lloop4:
    # Process 4 doubles per iteration using 256-bit AVX vectors.
    cmpq        $4, %rdi
    jl          .Lrem4

    vmovupd     (%rsi), %ymm1           # load x[i..i+3]
    vmulpd      %ymm0, %ymm1, %ymm1     # a * x[i..i+3]
    vaddpd      (%rdx), %ymm1, %ymm1    # + y[i..i+3]
    vmovupd     %ymm1, (%rdx)           # store result back to y

    addq        $32, %rsi
    addq        $32, %rdx
    subq        $4, %rdi
    jmp         .Lloop4

.Lrem4:
    # At this point %rdi holds n % 4 in [0, 3].

    # Handle a pair of doubles (128-bit) if the count has bit 1 set.
    testl       $2, %edi
    je          .Lrem1

    vmovupd     (%rsi), %xmm1
    vmulpd      %xmm0, %xmm1, %xmm1
    vaddpd      (%rdx), %xmm1, %xmm1
    vmovupd     %xmm1, (%rdx)

    addq        $16, %rsi
    addq        $16, %rdx

.Lrem1:
    # Handle the final scalar double if the count is odd.
    testl       $1, %edi
    je          .Ldone

    vmovsd      (%rsi), %xmm1
    vmulpd      %xmm0, %xmm1, %xmm1
    vaddsd      (%rdx), %xmm1, %xmm1
    vmovsd      %xmm1, (%rdx)

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
