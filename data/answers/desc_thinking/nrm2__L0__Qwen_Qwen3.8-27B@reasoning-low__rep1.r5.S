.code64
.text
.globl nrm2
.type nrm2, @function

nrm2:
    # %rdi = n, %rsi = x
    # Return: %xmm0 = sqrt(sum(x[i]^2))

    # Split n into 4-element groups and remainder
    mov     %rdi, %rax
    shr     $2, %rax              # %rax = n / 4
    and     $3, %rdi              # %rdi = n % 4

    # Main vectorized loop: 4 doubles per iteration
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator

.Lloop:
    vmovupd (%rsi), %ymm1         # load 4 doubles
    add     $32, %rsi
    vmulpd  %ymm1, %ymm1, %ymm1   # square each
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    dec     %rax
    jnz     .Lloop

    # Reduce ymm0 = [a, b, c, d] to scalar in xmm1
    vmovapd      %xmm0, %xmm0         # xmm0 = [a, b]
    vextractf128 $1, %ymm0, %xmm1     # xmm1 = [c, d]
    vaddpd       %xmm0, %xmm1, %xmm1  # xmm1 = [a+c, b+d]
    vunpckhpd    %xmm1, %xmm1, %xmm0  # xmm0 = [b+d, b+d]
    vaddsd       %xmm0, %xmm1, %xmm1  # xmm1[0] = a+b+c+d

    # Scalar tail: process remaining 0-3 elements
.Ltail_loop:
    test    %rdi, %rdi
    jz      .Lend
    vmovsd  (%rsi), %xmm2
    add     $8, %rsi
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm1
    dec     %rdi
    jmp     .Ltail_loop

.Lend:
    vsqrtsd %xmm1, %xmm1, %xmm0
    vzeroupper
    ret

.size nrm2, .-nrm2
