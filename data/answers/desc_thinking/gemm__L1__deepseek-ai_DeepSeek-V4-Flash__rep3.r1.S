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

    # Save arguments
    movq %rdi, %r10        # ni
    movq %rsi, %r11        # nj
    movq %rdx, %r12        # nk
    movq %r8, %r13         # A
    movq %r9, %r14         # B
    movq %rcx, %r15        # C  (careful: rcx is also used for counter later)

    # Save alpha and beta
    vmovsd %xmm0, 0(%rsp)  # store alpha
    vmovsd %xmm1, 8(%rsp)  # store beta
    vbroadcastsd 0(%rsp), %ymm10   # alpha broadcast
    vbroadcastsd 8(%rsp), %ymm11   # beta broadcast

    xorq %rbx, %rbx        # i = 0
.Li:
    cmpq %r10, %rbx
    jge .Ldone

    # C row pointer: C + i*nj
    movq %r15, %rax
    movq %rbx, %rdx
    imulq %r11, %rdx
    shlq $3, %rdx          # multiply by 8 (double size)
    addq %rdx, %rax
    movq %rax, %r9         # C_row

    # beta * C[i][j] for all j
    xorq %rsi, %rsi        # j = 0
.Lj_beta:
    cmpq %r11, %rsi
    jge .Lbeta_end
    
    # Process 4 at a time if possible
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
    mulsd 8(%rsp), %xmm0   # multiply by beta
    movsd %xmm0, (%r9,%rsi,8)
    incq %rsi
    jmp .Lj_beta
.Lbeta_end:

    # k loop
    xorq %rcx, %rcx        # k = 0
.Lk:
    cmpq %r12, %rcx
    jge .Lk_end

    # Compute A[i][k] = *(A + i*nk + k)
    movq %r13, %rax
    movq %rbx, %rdx
    imulq %r12, %rdx       # i*nk
    addq %rcx, %rdx
    shlq $3, %rdx
    addq %rdx, %rax
    movsd (%rax), %xmm0    # a_ik
    vbroadcastsd %xmm0, %ymm0   # broadcast a_ik
    vmulpd %ymm10, %ymm0, %ymm0 # ymm0 = alpha * a_ik

    # B[k][j] row pointer: B + k*nj
    movq %r14, %rax
    movq %rcx, %rdx
    imulq %r11, %rdx       # k*nj
    shlq $3, %rdx
    addq %rdx, %rax        # rax = &B[k][0]

    # C[i][j] += alpha*a_ik * B[k][j]
    xorq %rsi, %rsi        # j = 0
.Lj_acc:
    cmpq %r11, %rsi
    jge .Lj_acc_end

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
