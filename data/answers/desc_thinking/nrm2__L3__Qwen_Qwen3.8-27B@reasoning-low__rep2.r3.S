.code64
.globl nrm2
.type nrm2, @function
.text
nrm2:
    mov     %rdi, %rcx
    xorpd   %xmm0, %xmm0
    shr     $1, %rcx

.Lpair:
    test    %rcx, %rcx
    jz      .Lscalar
    movupd  (%rsi), %xmm1
    mulpd   %xmm1, %xmm1
    addpd   %xmm1, %xmm0
    add     $16, %rsi
    dec     %rcx
    jnz     .Lpair

.Lscalar:
    test    $1, %rdi
    jz      .Lsqrt
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0

.Lsqrt:
    movhlps %xmm0, %xmm1
    addsd   %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0
    ret
.size nrm2, .-nrm2
