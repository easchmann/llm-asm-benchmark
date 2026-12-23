# void scal(long n, double a, double *x)
#
# System V AMD64 ABI:
#   n -> %rdi    (long, n >= 1)
#   a -> %xmm0   (double)
#   x -> %rsi    (double *, in/out)
#
# Multiplies all n elements of x by a, in place.
# Uses AVX (256-bit) for blocks of 4 doubles, then 2, then 1.
# All vector loads/stores are unaligned-safe (vmovupd / vmovsd).

    .text
    .globl scal
    .type scal, @function

scal:
    .cfi_startproc

    # Broadcast a to all 4 lanes of %ymm1 (pure AVX, no AVX2 required).
    vmovddup    %xmm0, %xmm1                  # xmm1 = {a, a}
    vinsertf128 $1, %xmm1, %ymm1, %ymm1      # ymm1 = {a, a, a, a}

    # Defensive: nothing to do if n <= 0 (spec says n >= 1).
    testq       %rdi, %rdi
    jle         .Ldone

    # ---- main loop: process 4 doubles per iteration ----
.Lloop4:
    cmpq        $4, %rdi
    jb          .Lloop2
    vmovupd     (%rsi), %ymm0                 # load 4 doubles
    vmulpd      %ymm1, %ymm0, %ymm0           # x *= a
    vmovupd     %ymm0, (%rsi)
    addq        $32, %rsi
    subq        $4, %rdi
    jmp         .Lloop4

    # ---- cleanup: 2 remaining doubles ----
.Lloop2:
    cmpq        $2, %rdi
    jb          .Lloop1
    vmovupd     (%rsi), %xmm0                 # load 2 doubles
    vmulpd      %xmm1, %xmm0, %xmm0           # x *= a  (low 128 bits of %ymm1 = {a,a})
    vmovupd     %xmm0, (%rsi)
    addq        $16, %rsi
    subq        $2, %rdi

    # ---- cleanup: 1 remaining double ----
.Lloop1:
    testq       %rdi, %rdi
    jle         .Ldone
    vmovsd      (%rsi), %xmm0
    vmulsd      %xmm1, %xmm0, %xmm0           # x *= a  (low lane of %xmm1 = a)
    vmovsd      %xmm0, (%rsi)

.Ldone:
    vzeroupper                                # clear upper YMM bits (AVX/SSE transition safety)
    ret

    .cfi_endproc
    .size scal, .-scal

    .section .note.GNU-stack,"",@progbits
