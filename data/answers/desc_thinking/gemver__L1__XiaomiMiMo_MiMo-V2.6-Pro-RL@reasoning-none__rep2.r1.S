    .text
    .globl gemver
gemver:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    # After entry: rsp points to ret addr
    # After 6 pushes: rsp = entry-48
    # After sub $8: rsp = entry-56
    # ret addr at 56(%rsp)
    # w at 64(%rsp), x at 72(%rsp), y at 80(%rsp), z at 88(%rsp)
    movq 64(%rsp), %rbx    # w
    movq 72(%rsp), %rbp    # x
    movq 80(%rsp), %r12    # y
    movq 88(%rsp), %r13    # z

    movsd %xmm0, %xmm14    # alpha
    movsd %xmm1, %xmm15    # beta

    movq %rdi, %r14        # n
    movq %rsi, %r15        # A

    # ========================================================================
    # Part 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ========================================================================
    xorq %rdi, %rdi
.L1i:
    cmpq %r14, %rdi
    jge .L1i_end

    movq %rdi, %rax
    imulq %r14, %rax
    leaq (%r15, %rax, 8), %rsi          # rsi = A + i*n*8

    vbroadcastsd (%rdx, %rdi, 8), %ymm8  # u1[i] x4
    vbroadcastsd (%r8, %rdi, 8), %ymm9   # u2[i] x4

    xorq %rax, %rax
    movq %r14, %r10
    andq $-4, %r10

.L1j_vec:
    cmpq %r10, %rax
    jge .L1j_rem
    vmovupd (%rcx, %rax, 8), %ymm0      # v1[j:j+4]
    vmovupd (%r9,  %rax, 8), %ymm1      # v2[j:j+4]
    vmulpd %ymm8, %ymm0, %ymm0
    vmulpd %ymm9, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd (%rsi, %rax, 8), %ymm0, %ymm0
    vmovupd %ymm0, (%rsi, %rax, 8)
    addq $4, %rax
    jmp .L1j_vec

.L1j_rem:
    cmpq %r14, %rax
    jge .L1i_next
    vmovsd (%rcx, %rax, 8), %xmm0
    vmulsd (%rdx, %rdi, 8), %xmm0, %xmm0
    vmovsd (%r9, %rax, 8), %xmm1
    vmulsd (%r8, %rdi, 8), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd (%rsi, %rax, 8), %xmm0, %xmm0
    vmovsd %xmm0, (%rsi, %rax, 8)
    incq %rax
    jmp .L1j_rem

.L1i_next:
    incq %rdi
    jmp .L1i

.L1i_end:
    vzeroupper

    # ========================================================================
    # Part 2 & 3: x[i] = x[i] + beta*sum_j A[j][i]*y[j] + z[i]
    # ========================================================================
    xorq %rdi, %rdi
.L2i:
    cmpq %r14, %rdi
    jge .L2i_end

    vxorpd %xmm5, %xmm5, %xmm5    # acc = 0
    xorq %rax, %rax
.L2j:
    cmpq %r14, %rax
    jge .L2j_end
    movq %rax, %r11
    imulq %r14, %r11
    leaq (%r15, %r11, 8), %rsi    # A + j*n*8
    vmovsd (%rsi, %rdi, 8), %xmm0 # A[j][i]
    vmulsd (%r12, %rax, 8), %xmm0, %xmm0
    vaddsd %xmm0, %xmm5, %xmm5
    incq %rax
    jmp .L2j

.L2j_end:
    vmulsd %xmm15, %xmm5, %xmm5            # beta * acc
    vaddsd (%rbp, %rdi, 8), %xmm5, %xmm5    # + x[i]
    vaddsd (%r13, %rdi, 8), %xmm5, %xmm5    # + z[i]
    vmovsd %xmm5, (%rbp, %rdi, 8)           # x[i] = ...
    incq %rdi
    jmp .L2i

.L2i_end:

    # ========================================================================
    # Part 4: w[i] = w[i] + alpha * sum_j A[i][j]*x[j]
    # ========================================================================
    xorq %rdi, %rdi
.L4i:
    cmpq %r14, %rdi
    jge .L4i_end

    movq %rdi, %rax
    imulq %r14, %rax
    leaq (%r15, %rax, 8), %rsi

    vxorpd %ymm2, %ymm2, %ymm2
    xorq %rax, %rax
    movq %r14, %r10
    andq $-4, %r10

.L4j_vec:
    cmpq %r10, %rax
    jge .L4j_rem
    vmovupd (%rsi, %rax, 8), %ymm0
    vmovupd (%rbp, %rax, 8), %ymm1
    vmulpd %ymm0, %ymm1, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    addq $4, %rax
    jmp .L4j_vec

.L4j_rem:
    cmpq %r14, %rax
    jge .L4j_end
    vmovsd (%rsi, %rax, 8), %xmm0
    vmulsd (%rbp, %rax, 8), %xmm0, %xmm0
    vaddsd %xmm0, %xmm2, %xmm2
    incq %rax
    jmp .L4j_rem

.L4j_end:
    vextractf128 $1, %ymm2, %xmm1
    vaddpd %xmm1, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vzeroupper
    vmulsd %xmm14, %xmm2, %xmm2           # alpha * sum
    vaddsd (%rbx, %rdi, 8), %xmm2, %xmm2   # + w[i]
    vmovsd %xmm2, (%rbx, %rdi, 8)
    incq %rdi
    jmp .L4i

.L4i_end:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
