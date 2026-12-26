.globl nrm2
.type nrm2, @function
nrm2:
    .cfi_startproc
    test %rdi, %rdi
    jle .L_return_zero

    vxorpd %ymm0, %ymm0, %ymm0    # sum0 = 0
    vxorpd %ymm1, %ymm1, %ymm1    # sum1 = 0
    vxorpd %ymm2, %ymm2, %ymm2    # sum2 = 0
    vxorpd %ymm3, %ymm3, %ymm3    # sum3 = 0

    mov %rdi, %rcx
    shr $4, %rcx                  # rcx = n / 16 (number of 16-element chunks)
    je .L_tail_start

.L_loop16:
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmovupd 64(%rsi), %ymm6
    vmovupd 96(%rsi), %ymm7

    vmulpd %ymm4, %ymm4, %ymm4
    vmulpd %ymm5, %ymm5, %ymm5
    vmulpd %ymm6, %ymm6, %ymm6
    vmulpd %ymm7, %ymm7, %ymm7

    vaddpd %ymm4, %ymm0, %ymm0
    vaddpd %ymm5, %ymm1, %ymm1
    vaddpd %ymm6, %ymm2, %ymm2
    vaddpd %ymm7, %ymm3, %ymm3

    add $128, %rsi
    dec %rcx
    jne .L_loop16

.L_tail_start:
    and $15, %rdi                 # rdi = n % 16
    je .L_reduce

    mov %rdi, %rcx
    shr $3, %rcx                  # rcx = remaining / 8
    je .L_tail4

.L_loop8:
    vmovupd (%rsi), %ymm4
    vmovupd 32(%rsi), %ymm5

    vmulpd %ymm4, %ymm4, %ymm4
    vmulpd %ymm5, %ymm5, %ymm5

    vaddpd %ymm4, %ymm0, %ymm0
    vaddpd %ymm5, %ymm1, %ymm1

    add $64, %rsi
    dec %rcx
    jne .L_loop8

.L_tail4:
    and $7, %rdi                  # rdi = remaining % 8
    je .L_reduce

    mov %rdi, %rcx
    shr $2, %rcx                  # rcx = remaining / 4
    je .L_tail2

.L_loop4:
    vmovupd (%rsi), %ymm4

    vmulpd %ymm4, %ymm4, %ymm4

    vaddpd %ymm4, %ymm0, %ymm0

    add $32, %rsi
    dec %rcx
    jne .L_loop4

.L_tail2:
    and $3, %rdi                  # rdi = remaining % 4
    je .L_reduce

    mov %rdi, %rcx
    shr $1, %rcx                  # rcx = remaining / 2
    je .L_tail1

.L_loop2:
    vmovupd (%rsi), %xmm4

    vmulpd %xmm4, %xmm4, %xmm4

    vaddpd %xmm4, %xmm0, %xmm0

    add $16, %rsi
    dec %rcx
    jne .L_loop2

.L_tail1:
    test $1, %rdi
    je .L_reduce

    vmovsd (%rsi), %xmm4
    vmulsd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0

.L_reduce:
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    vhaddpd %xmm0, %xmm0, %xmm0

    vsqrtpd %xmm0, %xmm0
    vzeroupper
    ret

.L_return_zero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret
.cfi_endproc
.size nrm2, .-nrm2
