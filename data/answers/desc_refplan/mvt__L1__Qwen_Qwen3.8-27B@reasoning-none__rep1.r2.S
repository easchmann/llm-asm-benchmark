.text
.globl mvt
.type mvt, @function

mvt:
    # Inputs:
    #   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

    movq %rdi, %r12       # n
    movq %rsi, %r13       # x1
    movq %rdx, %r14       # x2
    movq %rcx, %r15       # y_1
    movq %r8,  %r11       # y_2
    movq %r9,  %r10       # A

    movq %r12, %rax
    andq $-4, %rax        # %rax = n & ~3 (vector limit)

    xorl %ecx, %ecx       # i = 0

.row_loop:
    cmpl %r12d, %ecx
    jae .row_end

    # &A[i][0]
    leaq (%r10, %rcx, 8), %rbx   # wrong: need 8*n offset, not 8*i
    # Fix: compute row offset properly
    movq %r12, %rbx
    imulq %rcx, %rbx
    shlq $3, %rbx
    leaq (%r10, %rbx), %rbx      # rbx = &A[i][0]

    vpxor %ymm2, %ymm2, %ymm2

    leaq (%r11, %rcx, 8), %rax
    vmovsd (%rax), %xmm3
    vbroadcastsd %xmm3, %ymm3

    leaq (%r13, %rcx, 8), %r8    # r8 = &x1[i]

    xorl %edx, %edx              # j = 0

    cmpl %eax, %edx
    jae .scalar_start

.vector_loop:
    leaq (%rbx, %rdx, 8), %rax
    vmovupd (%rax), %ymm4

    leaq (%r15, %rdx, 8), %rax
    vmovupd (%rax), %ymm5

    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    leaq (%r14, %rdx, 8), %rax
    vmovupd (%rax), %ymm5
    vmulpd %ymm3, %ymm4, %ymm4
    vaddpd %ymm5, %ymm4, %ymm5
    vmovupd %ymm5, (%rax)

    addl $4, %edx
    cmpl %eax, %edx
    jl .vector_loop

.scalar_start:
    cmpl %r12d, %edx
    je .store_x1

.scalar_loop:
    leaq (%rbx, %rdx, 8), %rax
    vmovsd (%rax), %xmm4

    leaq (%r15, %rdx, 8), %rax
    vmovsd (%rax), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2

    leaq (%r14, %rdx, 8), %rax
    vmovsd (%rax), %xmm5
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%rax)

    addl $1, %edx
    cmpl %r12d, %edx
    jl .scalar_loop

.store_x1:
    # Reduce ymm2 to scalar sum
    # ymm2 = [sum0, sum1, sum2, sum3]
    # We need sum0+sum1+sum2+sum3
    vextractf128 $1, %ymm2, %xmm5      # xmm5 = [sum2, sum3]
    vextractf128 $0, %ymm2, %xmm4      # xmm4 = [sum0, sum1]
    vaddpd %xmm4, %xmm5, %xmm5         # xmm5 = [sum0+sum2, sum1+sum3]
    vshufpd $5, %xmm5, %xmm5, %xmm5    # swap: [sum1+sum3, sum0+sum2]
    vaddpd %xmm5, %xmm4, %xmm4         # wait, this is wrong

    # Let me redo this properly:
    # xmm4 = [s0, s1], xmm5 = [s2, s3]
    # Add them element-wise: [s0+s2, s1+s3]
    # Then sum those two.
    vextractf128 $1, %ymm2, %xmm5
    vextractf128 $0, %ymm2, %xmm4
    vaddpd %xmm4, %xmm5, %xmm5         # xmm5 = [s0+s2, s1+s3]
    vshufpd $1, %xmm5, %xmm5, %xmm5    # [s1+s3, s0+s2]
    vaddsd %xmm5, %xmm5, %xmm5         # sum all four

    vaddsd (%r8), %xmm5, %xmm5
    vmovsd %xmm5, (%r8)

    addl $1, %ecx
    jmp .row_loop

.row_end:
    vzeroupper
    ret

.size mvt, .-mvt
