# void scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)
# System V x86-64: n -> rdi, a -> xmm0, x -> rsi

    .text
    .globl  scal
    .type   scal, @function

scal:
    # ymm1 = broadcast a
    vbroadcastsd %xmm0, %ymm1
    vmovapd     %xmm0, %xmm3        # xmm3 = a (scalar)

    # ---- head loop: process scalars until x pointer is 32-byte aligned ----
.Lhead:
    testq       %rdi, %rdi          # any elements left?
    je          .Ldone
    testl       $31, %esi           # pointer 32-byte aligned?
    je          .Lmain
    vmulsd      (%rsi), %xmm3, %xmm2
    vmovsd      %xmm2, (%rsi)
    addq        $8, %rsi
    subq        $1, %rdi
    jmp         .Lhead

    # ---- main loop: 4 doubles per iteration with aligned AVX ops ----
.Lmain:
    cmpq        $4, %rdi
    jb          .Ltail
    vmovapd     (%rsi), %ymm0
    vmulpd      %ymm1, %ymm0, %ymm0
    vmovapd     %ymm0, (%rsi)
    addq        $32, %rsi
    subq        $4, %rdi
    jmp         .Lmain

    # ---- tail loop: remaining 1..3 elements, scalar ----
.Ltail:
    testq       %rdi, %rdi
    je          .Ldone
    vmulsd      (%rsi), %xmm3, %xmm2
    vmovsd      %xmm2, (%rsi)
    addq        $8, %rsi
    subq        $1, %rdi
    jmp         .Ltail

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
