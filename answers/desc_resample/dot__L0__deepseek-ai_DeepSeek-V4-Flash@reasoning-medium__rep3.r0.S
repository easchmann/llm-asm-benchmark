    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    vxorpd %ymm0, %ymm0, %ymm0   # acc0 = 0
    vxorpd %ymm1, %ymm1, %ymm1   # acc1 = 0

    movq %rdi, %r8               # r8 = n
    andq $3, %r8                 # r8 = n % 4 (remainder)
    movq %rdi, %r9
    andq $-4, %r9                # r9 = n & ~3 (multiple of 4)
    testq %r9, %r9
    jz .Lremainder_no_vector

    xorl %ecx, %ecx              # i = 0
.Lloop4:
    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd (%rdx,%rcx,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    addq $4, %rcx
    cmpq %r9, %rcx
    jae .Lendloop4

    vmovupd (%rsi,%rcx,8), %ymm2
    vmovupd (%rdx,%rcx,8), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1

    addq $4, %rcx
    cmpq %r9, %rcx
    jb .Lloop4
.Lendloop4:

    vaddpd %ymm1, %ymm0, %ymm0    # combine acc0 and acc1
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0    # xmm0 = [a0+a2, a1+a3]
    vpshufd $0x4e, %xmm0, %xmm1   # swap 64-bit halves
    vaddsd %xmm1, %xmm0, %xmm0    # final sum in xmm0[0]

.Lremainder_no_vector:
    testq %r8, %r8
    jz .Ldone
    movq %r9, %rcx               # start index for remainder
.Llooprem:
    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd (%rdx,%rcx,8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rcx
    decq %r8
    jnz .Llooprem

.Ldone:
    vzeroupper
    ret
    .size dot, .-dot
    .section .note.GNU-stack,"",@progbits
