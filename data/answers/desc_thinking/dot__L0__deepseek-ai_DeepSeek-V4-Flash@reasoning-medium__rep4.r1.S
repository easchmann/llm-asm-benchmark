    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    testq %rdi, %rdi
    jle .Lreturn_zero

    # Initialize accumulator to 0
    vxorpd %ymm0, %ymm0, %ymm0

    # rax = n / 4 (number of 4-element blocks)
    movq %rdi, %rax
    shrq $2, %rax
    # ecx = n % 4 (remainder)
    movl %edi, %ecx
    andl $3, %ecx

    # If there are 4-element blocks, process them
    testq %rax, %rax
    jz .Lhandle_remainder

.Lloop4:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    addq $32, %rdx
    decq %rax
    jnz .Lloop4

    # Horizontal add ymm0 to get sum of 4 doubles
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = high 2 doubles
    vaddpd %xmm1, %xmm0, %xmm0     # xmm0[0]=a0+a2, xmm0[1]=a1+a3
    vunpckhpd %xmm0, %xmm0, %xmm1  # xmm1[0]=a1+a3
    vaddsd %xmm1, %xmm0, %xmm0     # xmm0[0]=total

.Lhandle_remainder:
    # If remainder is 0, done
    testl %ecx, %ecx
    jz .Ldone

.Lloop_rem:
    vmovsd (%rsi), %xmm1
    vmulsd (%rdx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decl %ecx
    jnz .Lloop_rem

.Ldone:
    vzeroupper
    ret

.Lreturn_zero:
    vxorpd %xmm0, %xmm0, %xmm0
    ret

.size dot, .-dot
