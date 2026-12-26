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
    vxorpd  %ymm0, %ymm0, %ymm0

.Lloop:
    vmovupd %ymm1, (%rsi)
    add     $32, %rsi
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm0, %ymm1
    dec     %rax
    jnz     .Lloop

    # Horizontal sum: reduce [a, b, c, d] to a+b+c+d
    vmovapd      %xmm1, %xmm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd       %xmm1, %xmm1, %xmm2
    vmovhlps     %xmm2, %xmm1
    vaddsd       %xmm1, %xmm1, %xmm2
    vmovapd      %xmm0, %xmm1

    # Scalar tail: process remaining 0-3 elements
.Ltail_loop:
    test    %rdi, %rdi
    jz      .Lend
    vmovsd  %xmm1, (%rsi)
    add     $8, %rsi
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm0, %xmm1
    dec     %rdi
    jmp     .Ltail_loop

.Lend:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2
