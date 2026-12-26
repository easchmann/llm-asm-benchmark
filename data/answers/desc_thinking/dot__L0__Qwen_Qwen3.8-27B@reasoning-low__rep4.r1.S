    .text
    .globl dot
    .type dot, @function
    .size dot, .-dot

dot:
    # Arguments (System V ABI):
    #   rdi = n (long)
    #   rsi = x (const double *)
    #   rdx = y (const double *)
    # Return: xmm0 = result

    vpxor %ymm0, %ymm0, %ymm0       # acc0 = 0.0
    vpxor %ymm1, %ymm1, %ymm1       # acc1 = 0.0

    # Split n into n/8 chunks and remainder
    mov %rdi, %rcx
    and $7, %rcx                     # rcx = n % 8
    sub %rcx, %rdi                   # rdi = n - (n%8)
    shr $3, %rdi                     # rdi = (n - n%8) / 8

    # Main loop: process 8 doubles per iteration using two accumulators
.Lmain_loop:
    vmovupd 0(%rsi), %ymm2
    vmovupd 0(%rdx), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm2
    vmovupd 32(%rdx), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1

    add $64, %rsi
    add $64, %rdx
    dec %rdi
    jne .Lmain_loop

    # Combine the two accumulators
    vaddpd %ymm1, %ymm0, %ymm0

    # Horizontal sum: reduce 4 doubles in ymm0 to a single scalar
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [s2, s3]
    vextractf128 $0, %ymm0, %xmm0   # xmm0 = [s0, s1]
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [s0+s2, s1+s3]
    vshufpd $1, %xmm0, %xmm0, %xmm1 # xmm1 = [s1+s3, s0+s2]
    vaddsd %xmm1, %xmm0, %xmm0      # xmm0[0] = s0+s1+s2+s3

    # Process remaining 0-7 elements with scalar multiply-add
    test %rcx, %rcx
    jz .Ldone

.Lremainder:
    vmulsd (%rsi), %xmm0, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jne .Lremainder

.Ldone:
    vzeroupper
    ret

    .section .note.GNU-stack,"",@progbits
