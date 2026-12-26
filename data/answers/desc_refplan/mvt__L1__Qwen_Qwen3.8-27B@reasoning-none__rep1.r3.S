```asm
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

    # Compute &A[i][0] = A + i * n * 8
    movq %r12, %rbx
    imulq %rcx, %rbx
    shlq $3, %rbx
    leaq (%r10, %rbx), %rbx      # rbx = &A[i][0]

    vpxor %ymm2, %ymm2, %ymm2

    # y_2[i] broadcast
    leaq (%r11, %rcx, 8), %rax
    vmovsd (%rax), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # x1[i] address
    leaq (%r13, %rcx, 8), %r8    # r8 = &x1[i]

    xorl %edx, %edx              # j = 0

    cmpl %eax, %edx
    jae .scalar_start

.vector_loop:
    # Load A[i][j..j+3]
    leaq (%rbx, %rdx, 8), %rax
    vmovupd (%rax), %ymm4

    # Load y_1[j..j+3]
    leaq (%r15, %rdx, 8), %rax
    vmovupd (%rax), %ymm5

    # ymm4 = A[i][j..j+3] * y_1[j..j+3]
    vmulpd %ymm5, %ymm4, %ymm4

    # Accumulate into ymm2
    vaddpd %ymm4, %ymm2, %ymm2

    # x2[j..j+3] += A[i][j..j+3] * y_2[i]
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
    # Load A[i][j]
    leaq (%rbx, %rdx, 8), %rax
    vmovsd (%rax), %xmm4

    # Load y_1[j]
    leaq (%r15, %rdx, 8), %rax
    vmovsd (%rax), %xmm5
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2

    # x2[j] += A[i][j] * y_2[i]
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
    # ymm2 = [s0, s1, s2, s3]
    vextractf128 $1, %ymm2, %xmm5      # xmm5 = [s2, s3]
    vextractf128 $0, %ymm2, %xmm4      # xmm4 = [s0, s1]
    vaddpd %xmm4, %xmm5, %xmm5         # xmm5 = [s0+s2, s1+s3]
    vshufpd $1, %xmm5, %xmm5, %xmm5    # swap halves: [s1+s3, s0+s2]
    vaddsd %xmm5, %xmm5, %xmm5         # sum all four into lane 0

    # x1[i] += sum
    vaddsd (%r8), %xmm5, %xmm5
    vmovsd %xmm5, (%r8)

    addl $1, %ecx
    jmp .row_loop

.row_end:
    vzeroupper
    ret

.size mvt, .-mvt
