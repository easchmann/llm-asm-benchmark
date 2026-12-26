    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    test rdi, rdi
    jle .Lreturn_zero

    # Initialise accumulator to 0
    vxorpd %ymm0, %ymm0, %ymm0

    # rax = n / 4 (number of 4‑element blocks)
    mov rax, rdi
    shr rax, 2
    # ecx = n % 4 (remainder)
    mov ecx, edi
    and ecx, 3

    # If there are 4‑element blocks, process them
    test rax, rax
    jz .Lhandle_remainder

.Lloop4:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %rsi
    add $32, %rdx
    dec rax
    jnz .Lloop4

    # Horizontal add ymm0 to get sum of 4 doubles
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 2 doubles
    vaddpd %xmm1, %xmm0, %xmm0     # xmm0[0]=a0+a2, xmm0[1]=a1+a3
    vunpckhpd %xmm0, %xmm0, %xmm1  # xmm1[0]=a1+a3
    vaddsd %xmm1, %xmm0, %xmm0     # xmm0[0]=total

.Lhandle_remainder:
    # If remainder is 0, done
    test ecx, ecx
    jz .Ldone

.Lloop_rem:
    vmovsd (%rsi), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add $8, %rsi
    add $8, %rdx
    dec ecx
    jnz .Lloop_rem

.Ldone:
    vzeroupper
    ret

.Lreturn_zero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret
.size dot, .-dot
