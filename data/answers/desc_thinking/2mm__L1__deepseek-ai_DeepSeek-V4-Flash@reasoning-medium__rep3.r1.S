.globl mm2
.type mm2, @function
.text
mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $96, %rsp

    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl

    movsd %xmm0, -48(%rbp)   # alpha
    movsd %xmm1, -56(%rbp)   # beta

    movq 16(%rbp), %rax
    movq %rax, -64(%rbp)     # tmp
    movq 24(%rbp), %rax
    movq %rax, -72(%rbp)     # A
    movq 32(%rbp), %rax
    movq %rax, -80(%rbp)     # B
    movq 40(%rbp), %rax
    movq %rax, -88(%rbp)     # C
    movq 48(%rbp), %rax
    movq %rax, -96(%rbp)     # D

    # ---------- tmp = alpha * A * B ----------
    xorq %r8, %r8            # i = 0
.L1_i_loop:
    cmpq %r12, %r8
    jae .L1_i_done

    movq %r8, %rax
    imulq %r14, %rax         # rax = i * nk

    movq %r13, %r9
    andq $-4, %r9            # floor(nj / 4) * 4
    xorq %r11, %r11          # j = 0

.L1_j_vec_loop:
    cmpq %r9, %r11
    jge .L1_j_tail_start

    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rbx, %rbx          # k = 0

.L1_k_vec_loop:
    cmpq %r14, %rbx
    jge .L1_k_vec_done

    leaq (%rax,%rbx), %rdx
    movq -72(%rbp), %rsi
    movsd (%rsi,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    movq %rbx, %rdx
    imulq %r13, %rdx
    addq %r11, %rdx
    movq -80(%rbp), %rsi
    vmovupd (%rsi,%rdx,8), %ymm2

    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    incq %rbx
    jmp .L1_k_vec_loop

.L1_k_vec_done:
    movsd -48(%rbp), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm0

    movq %r8, %rdx
    imulq %r13, %rdx
    addq %r11, %rdx
    movq -64(%rbp), %rsi
    vmovupd %ymm0, (%rsi,%rdx,8)

    addq $4, %r11
    jmp .L1_j_vec_loop

.L1_j_tail_start:
    movq %r9, %r11

.L1_j_scalar_loop:
    cmpq %r13, %r11
    jge .L1_i_increment

    vxorpd %xmm0, %xmm0, %xmm0
    xorq %rbx, %rbx

.L1_k_scalar_loop:
    cmpq %r14, %rbx
    jge .L1_k_scalar_done

    leaq (%rax,%rbx), %rdx
    movq -72(%rbp), %rsi
    movsd (%rsi,%rdx,8), %xmm1

    movq %rbx, %rdx
    imulq %r13, %rdx
    addq %r11, %rdx
    movq -80(%rbp), %rsi
    movsd (%rsi,%rdx,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rbx
    jmp .L1_k_scalar_loop

.L1_k_scalar_done:
    mulsd -48(%rbp), %xmm0

    movq %r8, %rdx
    imulq %r13, %rdx
    addq %r11, %rdx
    movq -64(%rbp), %rsi
    movsd %xmm0, (%rsi,%rdx,8)

    incq %r11
    jmp .L1_j_scalar_loop

.L1_i_increment:
    incq %r8
    jmp .L1_i_loop
.L1_i_done:

    # ---------- D = beta * D + tmp * C ----------
    xorq %r8, %r8            # i = 0
.L2_i_loop:
    cmpq %r12, %r8
    jae .L2_i_done

    movq %r15, %r9
    andq $-4, %r9            # floor(nl / 4) * 4
    xorq %r11, %r11          # j = 0

.L2_j_vec_loop:
    cmpq %r9, %r11
    jge .L2_j_tail_start

    movq %r8, %rdx
    imulq %r15, %rdx
    addq %r11, %rdx
    movq -96(%rbp), %rsi
    vmovupd (%rsi,%rdx,8), %ymm0

    movsd -56(%rbp), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm0

    xorq %rbx, %rbx          # k = 0

.L2_k_vec_loop:
    cmpq %r13, %rbx
    jge .L2_k_vec_done

    movq %r8, %rdx
    imulq %r13, %rdx
    addq %rbx, %rdx
    movq -64(%rbp), %rsi
    movsd (%rsi,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    movq %rbx, %rdx
    imulq %r15, %rdx
    addq %r11, %rdx
    movq -88(%rbp), %rsi
    vmovupd (%rsi,%rdx,8), %ymm2

    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    incq %rbx
    jmp .L2_k_vec_loop

.L2_k_vec_done:
    movq %r8, %rdx
    imulq %r15, %rdx
    addq %r11, %rdx
    movq -96(%rbp), %rsi
    vmovupd %ymm0, (%rsi,%rdx,8)

    addq $4, %r11
    jmp .L2_j_vec_loop

.L2_j_tail_start:
    movq %r9, %r11

.L2_j_scalar_loop:
    cmpq %r15, %r11
    jge .L2_i_increment

    movq %r8, %rdx
    imulq %r15, %rdx
    addq %r11, %rdx
    movq -96(%rbp), %rsi
    movsd (%rsi,%rdx,8), %xmm0
    mulsd -56(%rbp), %xmm0

    xorq %rbx, %rbx

.L2_k_scalar_loop:
    cmpq %r13, %rbx
    jge .L2_k_scalar_done

    movq %r8, %rdx
    imulq %r13, %rdx
    addq %rbx, %rdx
    movq -64(%rbp), %rsi
    movsd (%rsi,%rdx,8), %xmm1

    movq %rbx, %rdx
    imulq %r15, %rdx
    addq %r11, %rdx
    movq -88(%rbp), %rsi
    movsd (%rsi,%rdx,8), %xmm2

    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rbx
    jmp .L2_k_scalar_loop

.L2_k_scalar_done:
    movq %r8, %rdx
    imulq %r15, %rdx
    addq %r11, %rdx
    movq -96(%rbp), %rsi
    movsd %xmm0, (%rsi,%rdx,8)

    incq %r11
    jmp .L2_j_scalar_loop

.L2_i_increment:
    incq %r8
    jmp .L2_i_loop
.L2_i_done:

    vzeroupper
    addq $96, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm2, .-mm2
