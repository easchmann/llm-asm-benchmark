# void scal(long n, double a, double *x)
# Multiplies every element of x[0..n-1] by a, in place.
# systemd cuidad: AT&T syntax, System V ABI, AVX (no AVX-512).

    .text
    .globl  scal
    .type   scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    vbroadcastsd %xmm0, %ymm0      # ymm0 = {a, a, a, a}

    mov    %rdi, %rcx              # rcx = n
    shr    $4, %rcx                # count of 16-double (128-byte) blocks
    jz     .Ltail16

.Lvecloop:
    vmulpd    0(%rsi), %ymm0, %ymm1
    vmulpd   32(%rsi), %ymm0, %ymm2
    vmulpd   64(%rsi), %ymm0, %ymm3
    vmulpd   96(%rsi), %ymm0, %ymm4
    vmovupd  %ymm1,  0(%rsi)
    vmovupd  %ymm2, 32(%rsi)
    vmovupd  %ymm3, 64(%rsi)
    vmovupd  %ymm4, 96(%rsi)
    add      $128, %rsi
    dec      %rcx
    jnz      .Lvecloop

    and      $15, %rdi              # remainder after 16-element blocks
    jz       .Ldone

.Ltail16:
    cmp      $4, %rdi
    jb       .Ltail2
.Ltail4loop:
    vmulpd   (%rsi), %ymm0, %ymm1
    vmovupd  %ymm1, (%rsi)
    add      $32, %rsi
    sub      $4, %rdi
    cmp      $4, %rdi
    jae      .Ltail4loop
    test     %rdi, %rdi
    je       .Ldone

.Ltail2:
    test     $2, %rdi
    jz       .Ltail1
    vmulpd   (%rsi), %xmm0, %xmm1   # 2 doubles via SSE-width op
    vmovupd  %xmm1, (%rsi)
    add      $16, %rsi

.Ltail1:
    test     $1, %rdi
    jz       .Ldone
    vmulsd   (%rsi), %xmm0, %xmm1   # final scalar double
    vmovsd   %xmm1, (%rsi)

.Ldone:
    vzeroupper
    ret

    .size   scal, .-scal
