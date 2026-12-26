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
    andq $-4, %rax        # %rax = n & ~3

    xorl %ecx, %ecx       # i = 0

.row_loop:
    cmpl %ecx, %r12d
    jae .row_end

    # &A[i][0]
    movq %r12, %rbx
    imulq %rcx, %rbx
    shlq $3, %rbx
    leaq (%r10, %rbx), %rbx

    vpxor %ymm2, %ymm2, %ymm2

    leaq (%r11, %rcx, 8), %rax
    vmovsd (%rax), %xmm3
    vbroadcastsd %xmm3, %ymm3

    leaq (%r13, %rcx, 8), %r8    # r8 = &x1[i]

    xorl %edx, %edx              # j = 0

    cmpl %r9d, %edx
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
    cmpl %r9d, %edx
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
    vextractf128 $1, %ymm2, %xmm5
    vmovlhps %xmm2, %ymm2, %xmm2
    vaddpd %xmm2, %xmm5, %xmm5
    vshufpd $1, %xmm5, %xmm5, %xmm5
    vaddsd %xmm5, %xmm5, %xmm5

    vaddsd (%r8), %xmm5, %xmm5
    vmovsd %xmm5, (%r8)

    addl $1, %ecx
    jmp .row_loop

.row_end:
    vzeroupper
    ret

.size mvt, .-mvt
