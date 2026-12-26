.text
.globl trmv
trmv:
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # n
    leaq (,%rdi,8), %r13     # row stride in bytes = n * 8
    movq %rsi, %r10          # row pointer, initially L[0]
    xorl %r8d, %r8d          # i = 0

.Louter:
    cmpq %r12, %r8
    jge .Ldone

    leaq 1(%r8), %r11        # row_len = i + 1
    movq %r11, %r14
    shrq $2, %r14            # full 4-element vector chunks
    movq %r11, %r15
    andq $3, %r15            # remaining scalar elements

    vxorpd %ymm0, %ymm0, %ymm0
    xorl %r9d, %r9d          # j = 0

    testq %r14, %r14
    jz .Lreduce

.Lvec_loop:
    vmovupd (%r10,%r9,8), %ymm1
    vmovupd (%rdx,%r9,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %r9
    decq %r14
    jnz .Lvec_loop

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

    testq %r15, %r15
    jz .Lstore

.Ltail_loop:
    vmovsd (%r10,%r9,8), %xmm1
    vmovsd (%rdx,%r9,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r9
    decq %r15
    jnz .Ltail_loop

.Lstore:
    leaq (%rcx,%r8,8), %rax
    vmovsd %xmm0, (%rax)

    addq %r13, %r10
    incq %r8
    jmp .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    ret
