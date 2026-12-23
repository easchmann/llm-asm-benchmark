.globl mm2
.type mm2, @function
.text
mm2:
    # prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Save arguments
    movq %rdi, %r12           # ni
    movq %rsi, %r13           # nj
    movq %rdx, %r14           # nk
    movq %rcx, %r15           # nl
    movsd %xmm0, -8(%rbp)     # alpha
    movsd %xmm1, -16(%rbp)    # beta
    movq 16(%rbp), %rax
    movq %rax, -24(%rbp)      # tmp
    movq 24(%rbp), %rax
    movq %rax, -32(%rbp)      # A
    movq 32(%rbp), %rax
    movq %rax, -40(%rbp)      # B
    movq 40(%rbp), %rax
    movq %rax, -48(%rbp)      # C
    movq 48(%rbp), %rax
    movq %rax, -56(%rbp)      # D

    # ============ First multiplication: tmp = alpha * A * B ============
    xorq %r8, %r8             # i = 0
.L1_i_loop:
    cmpq %r12, %r8
    jae .L1_i_done

    # compute i*nk, keep in %rax for k loop
    movq %r8, %rax
    imulq %r14, %rax          # rax = i*nk

    # vector loop over j
    movq %r13, %r9
    andq $-4, %r9             # r9 = nj rounded down to multiple of 4
    xorq %r11, %r11           # jj = 0
.L1_j_vec_loop:
    cmpq %r9, %r11
    jge .L1_j_tail_start

    vxorpd %ymm0, %ymm0, %ymm0   # acc = 0
    xorq %rbx, %rbx           # k = 0
.L1_k_loop:
    cmpq %r14, %rbx
    jge .L1_k_done

    # load A[i][k]
    leaq (%rax,%rbx), %rdx    # i*nk + k
    movq -32(%rbp), %rsi      # A base
    movsd (%rsi,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1 # broadcast a

    # load B[k][jj:jj+4]
    movq %rbx, %rdx
    imulq %r13, %rdx          # k*nj
    addq %r11, %rdx           # k*nj + jj
    movq -40(%rbp), %rsi      # B base
    vmovupd (%rsi,%rdx,8), %ymm2

    # ymm0 += ymm1 * ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    incq %rbx
    jmp .L1_k_loop
.L1_k_done:

    # multiply by alpha
    movsd -8(%rbp), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm0

    # store to tmp[i][jj]
    movq %r8, %rdx
    imulq %r13, %rdx          # i*nj
    addq %r11, %rdx           # i*nj + jj
    movq -24(%rbp), %rsi      # tmp base
    vmovupd %ymm0, (%rsi,%rdx,8)

    addq $4, %r11
    jmp .L1_j_vec_loop

.L1_j_tail_start:
    # scalar tail for j
    movq %r9, %r11
.L1_j_scalar_loop:
    cmpq %r13, %r11
    jge .L1_i_increment

    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rbx, %rbx
.L1_k_scalar_loop:
    cmpq %r14, %rbx
    jge .L1_k_scalar_done

    # A[i][k]
    leaq (%rax,%rbx), %rdx
    movq -32(%rbp), %rsi
    movsd (%rsi,%rdx,8), %xmm1
    # B[k][j]
    movq %rbx, %rdx
    imulq %r13, %rdx
    addq %r11, %rdx
    movq -40(%rbp), %rsi
    movsd (%rsi,%rdx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rbx
    jmp .L1_k_scalar_loop
.L1_k_scalar_done:
    # multiply by alpha
    mulsd -8(%rbp), %xmm0

    # store to tmp[i][j]
    movq %r8, %rdx
    imulq %r13, %rdx
    addq %r11, %rdx
    movq -24(%rbp), %rsi
    movsd %xmm0, (%rsi,%rdx,8)

    incq %r11
    jmp .L1_j_scalar_loop

.L1_i_increment:
    incq %r8
    jmp .L1_i_loop
.L1_i_done:

    # ============ Second multiplication: D = beta*D + tmp*C ============
    xorq %r8, %r8             # i = 0
.L2_i_loop:
    cmpq %r12, %r8
    jae .L2_i_done

    # vector loop over j
    movq %r15, %r9            # nl
    andq $-4, %r9             # nl rounded down to multiple of 4
    xorq %r11, %r11           # jj = 0
.L2_j_vec_loop:
    cmpq %r9, %r11
    jge .L2_j_tail_start

    # load D[i][jj] vector and multiply by beta
    movq %r8, %rdx
    imulq %r15, %rdx          # i*nl
    addq %r11, %rdx
    movq -56(%rbp), %rsi
    vmovupd (%rsi,%rdx,8), %ymm0
    movsd -16(%rbp), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm0

    xorq %rbx, %rbx           # k = 0
.L2_k_loop:
    cmpq %r13, %rbx
    jge .L2_k_done

    # tmp[i][k]
    movq %r8, %rdx
    imulq %r13, %rdx          # i*nj
    addq %rbx, %rdx
    movq -24(%rbp), %rsi
    movsd (%rsi,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # C[k][jj:jj+4]
    movq %rbx, %rdx
    imulq %r15, %rdx          # k*nl
    addq %r11, %rdx
    movq -48(%rbp), %rsi
    vmovupd (%rsi,%rdx,8), %ymm2

    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    incq %rbx
    jmp .L2_k_loop
.L2_k_done:
    # store to D[i][jj]
    movq %r8, %rdx
    imulq %r15, %rdx
    addq %r11, %rdx
    movq -56(%rbp), %rsi
    vmovupd %ymm0, (%rsi,%rdx,8)

    addq $4, %r11
    jmp .L2_j_vec_loop

.L2_j_tail_start:
    # scalar tail for j
    movq %r9, %r11
.L2_j_scalar_loop:
    cmpq %r15, %r11
    jge .L2_i_increment

    # load D[i][j] and multiply by beta
    movq %r8, %rdx
    imulq %r15, %rdx
    addq %r11, %rdx
    movq -56(%rbp), %rsi
    movsd (%rsi,%rdx,8), %xmm0
    mulsd -16(%rbp), %xmm0

    xorq %rbx, %rbx
.L2_k_scalar_loop:
    cmpq %r13, %rbx
    jge .L2_k_scalar_done

    # tmp[i][k]
    movq %r8, %rdx
    imulq %r13, %rdx
    addq %rbx, %rdx
    movq -24(%rbp), %rsi
    movsd (%rsi,%rdx,8), %xmm1
    # C[k][j]
    movq %rbx, %rdx
    imulq %r15, %rdx
    addq %r11, %rdx
    movq -48(%rbp), %rsi
    movsd (%rsi,%rdx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rbx
    jmp .L2_k_scalar_loop
.L2_k_scalar_done:
    # store to D[i][j]
    movq %r8, %rdx
    imulq %r15, %rdx
    addq %r11, %rdx
    movq -56(%rbp), %rsi
    movsd %xmm0, (%rsi,%rdx,8)

    incq %r11
    jmp .L2_j_scalar_loop

.L2_i_increment:
    incq %r8
    jmp .L2_i_loop
.L2_i_done:

    # epilogue
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    movq %rbp, %rsp
    popq %rbp
    ret
.size mm2, .-mm2
