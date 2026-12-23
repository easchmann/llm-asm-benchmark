# void scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)
#
# System V AMD64 calling convention:
#   rdi  = n        (long)
#   xmm0 = a        (double)
#   rsi  = x        (double *)

    .text
    .globl scal
scal:
    # Broadcast the scalar a into all lanes of a ymm register.
    vbroadcastsd    %xmm0, %ymm0

    # Keep n in a callee-saved-free scratch register.
    movq            %rdi, %r8

    # Nothing to do?
    testq           %r8, %r8
    jz              .Ldone

    #---------------------------------------------------------------
    # Peeling loop: handle one element at a time until the pointer is
    # aligned to a 32-byte boundary (or we run out of elements).
    #---------------------------------------------------------------
.Lalign:
    testq           %r8, %r8
    jz              .Ldone
    testl           $31, %esi
    jz              .Laligned

    vmovsd          (%rsi), %xmm1
    vmulsd          %xmm0, %xmm1, %xmm1
    vmovsd          %xmm1, (%rsi)

    addq            $8, %rsi
    decq            %r8
    jmp             .Lalign

    #---------------------------------------------------------------
    # Main vector loop: 4 doubles (32 bytes) per iteration.
    #---------------------------------------------------------------
.Laligned:
    cmpq            $4, %r8
    jnge            .Ltail

.Lvec_loop:
    vmovupd         (%rsi), %ymm1
    vmulpd          %ymm0, %ymm1, %ymm1
    vmovupd         %ymm1, (%rsi)

    addq            $32, %rsi
    subq            $4, %r8
    cmpq            $4, %r8
    jge             .Lvec_loop

    #---------------------------------------------------------------
    # Scalar tail: remaining 0..3 elements one at a time.
    #---------------------------------------------------------------
.Ltail:
    testq           %r8, %r8
    jz              .Ldone

.Lscalar_tail:
    vmovsd          (%rsi), %xmm1
    vmulsd          %xmm0, %xmm1, %xmm1
    vmovsd          %xmm1, (%rsi)

    addq            $8, %rsi
    decq            %r8
    jnz             .Lscalar_tail

.Ldone:
    vzeroupper
    ret
