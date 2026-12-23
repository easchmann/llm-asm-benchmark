.text
.globl trmv
.type trmv, @function

trmv:
    pushq %r12            # save callee-saved register
    movq %rdi, %r10       # r10 = n
    xorl %r8d, %r8d       # i = 0

.Lrow_loop:
    cmpq %r10, %r8        # if (i >= n)
    jae .Ldone

    # r12 = L + i * n * 8  (row base)
    movq %r10, %rax
    imulq %r8, %rax
    leaq (%rsi,%rax,8), %r12

    # cnt = (i + 1) / 4   (number of 4-element vector iterations)
    leaq 1(%r8), %rax
    shrq $2, %rax
    movq %rax, %r11

    # acc = 0
    vxorpd %ymm0, %ymm0, %ymm0

    # vector loop over groups of 4
    xorl %r9d, %r9d       # j = 0
    testq %r11, %r11
    jz .Lafter_vec
.Lvec_loop:
    vmovupd (%r12,%r9,8), %ymm1   # load 4 L[i][j..j+3]
    vmovupd (%rdx,%r9,8), %ymm2   # load 4 x[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm1    # multiply
    vaddpd %ymm1, %ymm0, %ymm0    # accumulate
    addq $4, %r9
    decq %r11
    jnz .Lvec_loop

.Lafter_vec:
    # horizontal sum of ymm0 into xmm0 (scalar)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # scalar tail for remaining elements
.Lscalar_tail:
    cmpq %r8, %r9         # if (j > i)
    ja .Lstore
    vmovsd (%r12,%r9,8), %xmm1   # L[i][j]
    vmovsd (%rdx,%r9,8), %xmm2   # x[j]
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r9
    jmp .Lscalar_tail

.Lstore:
    vmovsd %xmm0, (%rcx,%r8,8)   # y[i] = sum
    incq %r8
    jmp .Lrow_loop

.Ldone:
    popq %r12
    ret

.size trmv, .-trmv
