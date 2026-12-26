# void scal(long n, double a, double *x)
# System V AMD64 calling convention:
#   arg1 n -> rdi
#   arg2 a -> xmm0 (low 64 bits)
#   arg3 x -> rsi (3rd argument; FP args don't consume integer registers)
# Computes x[i] = a * x[i] for i in [0, n), n >= 1.
#
# Register lanes per register for double precision:
#   XMM = 2 doubles, YMM = 4 doubles  <-- step/count must match this!

    .text
    .globl  scal
    .type   scal, @function
scal:
    # xmm0 currently holds a in the low lane.
    # ymm0 = [ a, a, a, a ]  (AVX2: broadcasts low qword of xmm to all lanes)
    vbroadcastsd %xmm0, %ymm0
    # Low 128 bits of ymm0 are [a, a], and xmm0 still holds [a, ?],
    # so we can keep using xmm0 for the 2-wide loop and scalar tail.

.Lloop8:
    cmpl        $4, %edi
    jb          .Lloop4
    # YMM = 4 doubles
    vmulpd      (%rsi), %ymm0, %ymm1        # multiply 4 doubles
    vmovupd     %ymm1, (%rsi)               # store back (unaligned OK)
    addq        $32, %rsi
    subl        $4, %edi
    jmp         .Lloop8

.Lloop4:
    cmpl        $2, %edi
    jb          .Ltail
    # XMM = 2 doubles
    vmulpd      (%rsi), %xmm0, %xmm1        # multiply 2 doubles
    vmovupd     %xmm1, (%rsi)
    addq        $16, %rsi
    subl        $2, %edi

.Ltail:
    testl       %edi, %edi
    je          .Ldone
    # Scalar tail: handle remaining 1..1 elements (edi is 0 or 1 here)
.Ltail_loop:
    vmulsd      (%rsi), %xmm0, %xmm1        # multiply one double (low lane)
    vmovsd      %xmm1, (%rsi)
    addq        $8, %rsi
    decl        %edi
    jne         .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
