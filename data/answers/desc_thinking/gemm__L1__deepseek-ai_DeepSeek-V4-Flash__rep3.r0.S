    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r10        # ni
    movq %rsi, %r11        # nj
    movq %rdx, %r12        # nk
    movq %rcx, %r13        # C
    movq %r8, %r14         # A
    movq %r9, %r15         # B

    vbroadcastsd %xmm0, %ymm10   # alpha
    vbroadcastsd %xmm1, %ymm11   # beta

    xorq %rbx, %rbx        # i = 0
.Li:
    cmpq %r10, %rbx
    jge .Ldone

    # C row pointer
    movq %r13, %rax
    imulq %r11, %rbx
    addq %rbx, %rax        # rax = &C[i][0]
    movq %rax, %r9         # C_row

    # beta * C[i][j]  for all j
    xorq %rsi, %rsi        # j = 0
.Lj_beta:
    cmpq %r11, %rsi
    jge .Lbeta_end
    # 4-wide loop
    movq %r11, %rdx
    subq %rsi, %rdx
    cmpq $4, %rdx
    jl .Lbeta_scalar
    vmovupd (%r9,%rsi,8), %ymm0
    vmulpd %ymm11, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rsi,8)
    addq $4, %rsi
    jmp .Lj_beta
.Lbeta_scalar:
    movsd (%r9,%rsi,8), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r9,%rsi,8)
    incq %rsi
    jmp .Lj_beta
.Lbeta_end:

    # k loop
    xorq %rcx, %rcx        # k = 0
.Lk:
    cmpq %r12, %rcx
    jge .Lk_end

    # A[i][k]
    movq %r14, %rax
    imulq %r12, %rbx       # we already adjusted rbx earlier? We must restore rbx for i later
    # Actually, we have rbx = i (already incremented?). Do it differently.
    # We'll keep original i in rbp or stack.
    # Let's store:
    movq %rbx, %rbp        # rbp = i
    movq %r12, %rdx
    imulq %rbp, %rdx       # rdx = i*nk
    addq %rcx, %rdx
    movq %r14, %rax
    addq %rdx, %rax        # rax = &A[i][k]
    movsd (%rax), %xmm0    # a_ik
    vbroadcastsd %xmm0, %ymm0   # broadcast a_ik
    vmulpd %ymm10, %ymm0, %ymm0 # ymm0 = alpha * a_ik

    # B[k][j] row pointer
    movq %r15, %rax
    imulq %r11, %rcx       # k*nj
    addq %rcx, %rax        # rax = &B[k][0]

    # C[i][j] += alpha*a_ik * B[k][j]
    xorq %rsi, %rsi        # j = 0
.Lj_acc:
    cmpq %r11, %rsi
    jge .Lj_acc_end
    # 4-wide
    movq %r11, %rdx
    subq %rsi, %rdx
    cmpq $4, %rdx
    jl .Lj_acc_scalar
    vmovupd (%rax,%rsi,8), %ymm1      # B[k][j..j+3]
    vmulpd %ymm0, %ymm1, %ymm1        # alpha*a_ik * B
    vmovupd (%r9,%rsi,8), %ymm2       # C[i][j..j+3]
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rsi,8)
    addq $4, %rsi
    jmp .Lj_acc
.Lj_acc_scalar:
    movsd (%rax,%rsi,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd (%r9,%rsi,8), %xmm2
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r9,%rsi,8)
    incq %rsi
    jmp .Lj_acc
.Lj_acc_end:

    incq %rcx
    movq %rbp, %rbx        # restore i
    jmp .Lk
.Lk_end:

    incq %rbx              # i++
    jmp .Li
.Ldone:

    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
    .size gemm, .-gemm
