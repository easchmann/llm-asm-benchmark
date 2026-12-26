.text
.globl nrm2
.type nrm2, @function

# double nrm2(long n, const double *x)
# System V AMD64: n in rdi, x in rsi, return in xmm0
nrm2:
    vpxor   %ymm0, %ymm0, %ymm0           # accumulator (4 doubles)
    vpxor   %ymm1, %ymm1, %ymm1

    mov     %rdi, %rcx
    shr     $3, %rcx                      # process 8 at a time
    jz      .Lrest

.Lloop8:
    vmovupd (%rsi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vmulpd  %ymm2, %ymm2, %ymm2
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $64, %rsi
    dec     %rcx
    jnz     .Lloop8

.Lrest:
    vaddpd  %ymm1, %ymm0, %ymm0

    mov     %rdi, %rcx
    and     $7, %rcx
    jz      .Lred

.Lloop1:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %rsi
    dec     %rcx
    jnz     .Lloop1

.Lred:
    # Reduce 4 doubles in ymm0 to a single double
    vextractf128 $1, %ymm0, %xmm1        # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0          # 2 doubles
    vhaddpd %xmm0, %xmm0, %xmm0          # 1 double (in low lane)
    vsqrtsd %xmm0, %xmm0, %xmm0
    ret

    .size nrm2, .-nrm2
