# void scal(long n, double a, double *x)
# x[i] *= a for i in [0, n)
#
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi

    .text
    .globl scal
    .p2align 4
scal:
    # Broadcast the scalar a to all 4 lanes of a ymm register.
    vbroadcastsd   %xmm0, %ymm0        # ymm0 = [ a, a, a, a ]

.Lloop4:
    cmpq           $4, %rdi            # n >= 4 ?
    jb             .Ltail

    vmovupd        (%rsi), %ymm1       # load 4 doubles (unaligned OK)
    vmulpd         %ymm0, %ymm1, %ymm1
    vmovupd        %ymm1, (%rsi)       # store back in place
    addq           $32, %rsi
    subq           $4, %rdi
    jnz            .Lloop4
    jmp            .Ldone

.Ltail:
    # Handle remaining 0..3 elements with scalar multiplies.
    testq          %rdi, %rdi
    jz             .Ldone
.Ltail_loop:
    vmovsd         (%rsi), %xmm1
    vmulsd         %xmm0, %xmm1, %xmm1
    vmovsd         %xmm1, (%rsi)
    addq           $8, %rsi
    decq           %rdi
    jnz            .Ltail_loop

.Ldone:
    vzeroupper
    ret
