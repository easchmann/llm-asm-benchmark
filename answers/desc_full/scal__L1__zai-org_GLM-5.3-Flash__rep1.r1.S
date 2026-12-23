# void scal(long n, double a, double *x)
# System V AMD64 calling convention:
#   arg1 n -> rdi (integer register)
#   arg2 a -> xmm0 (SSE register)
#   arg3 x -> rsi (next integer register in sequence!)
#          (floating-point args do NOT consume integer registers,
#           so the pointer lands in rsi, not rdx)
# Computes x[i] = a * x[i] for i in [0, n), n >= 1

    .text
    .globl  scal
    .type   scal, @function
scal:
    # Broadcast a into both lanes of xmm0: xmm0 = [ a, a ]
    vmovddup    %xmm0, %xmm0

    # rsi = pointer to current element, rdi = remaining count
    # Note: the ymm0 equivalent of the broadcast is NOT built by
    # vmovddup on xmm0 (upper lanes would be zero), so we use only
    # xmm registers for the vector work below to stay correct, and
    # additionally provide a proper ymm broadcast via vbroadcastsd.
    vbroadcastsd %xmm0, %ymm0                # ymm0 = [ a, a, a, a ]

.Lloop8:
    cmpl        $8, %edi
    jb          .Lloop4
    # Process 8 doubles with one full YMM register
    vmulpd      (%rsi), %ymm0, %ymm1        # multiply 8 doubles
    vmovupd     %ymm1, (%rsi)               # store back (unaligned OK)
    addq        $32, %rsi
    subl        $8, %edi
    jmp         .Lloop8

.Lloop4:
    cmpl        $4, %edi
    jb          .Ltail
    # Process 4 doubles with one XMM register
    vmulpd      (%rsi), %xmm0, %xmm1        # multiply 4 doubles
    vmovupd     %xmm1, (%rsi)
    addq        $16, %rsi
    subl        $4, %edi

.Ltail:
    testl       %edi, %edi
    je          .Ldone
    # Scalar tail: handle remaining 1..3 elements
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
