.text
.globl mm2
.type mm2, @function

mm2:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    # Save sizes in callee-saved registers
    movq %rdi, %rbx          # ni
    movq %rsi, %r12          # nj
    movq %rdx, %r13          # nk
    movq %rcx, %r14          # nl

    # Save alpha and beta
    movsd %xmm0, -88(%rbp)   # alpha
    movsd %xmm1, -96(%rbp)   # beta

    # Save matrix pointers
    movq %r8, -48(%rbp)      # tmp
    movq %r9, -56(%rbp)      # A
    movq 16(%rbp), %rax
    movq %rax, -64(%rbp)     # B
    movq 24(%rbp), %rax
    movq %rax, -72(%rbp)     # C
    movq 32(%rbp), %rax
    movq %rax, -80(%rbp)     # D

    # ------------------------------------------------------------
    # tmp = alpha * A * B
    # tmp is ni x nj
    # ------------------------------------------------------------
    xorq %r15, %r15          # i = 0
.L_tmp_i:
    cmpq %rbx, %r15
    jge .L_tmp_done

    # r8 = A + i*nk
    movq -56(%rbp), %rax
    movq %r15, %rcx
    imulq %r13, %rcx
    leaq (%rax,%rcx,8), %r8

    # r9 = tmp + i*nj
    movq -48(%rbp), %rax
    movq %r15, %rcx
    imulq %r12, %rcx
    leaq (%rax,%rcx,8), %r9

    xorq %r10, %r10          # j = 0
.L_tmp_j:
    cmpq %r12, %r10
    jge .L_tmp_j_done

    xorpd %xmm4, %xmm4       # sum = 0
    xorq %r11, %r11          # k = 0
.L_tmp_k:
    cmpq %r13, %r11
    jge .L_tmp_k_done

    # sum += alpha * A[i][k] * B[k][j]
    movsd -88(%rbp), %xmm0
    mulsd (%r8,%r11,8), %xmm0

    movq -64(%rbp), %rax
    movq %r11, %rcx
    imulq %r12, %rcx
    addq %r10, %rcx
    mulsd (%rax,%rcx,8), %xmm0

    addsd %xmm0, %xmm4

    incq %r11
    jmp .L_tmp_k
.L_tmp_k_done:

    movsd %xmm4, (%r9,%r10,8)
    incq %r10
    jmp .L_tmp_j
.L_tmp_j_done:

    incq %r15
    jmp .L_tmp_i
.L_tmp_done:

    # ------------------------------------------------------------
    # D = tmp * C + beta * D
    # D is ni x nl
    # ------------------------------------------------------------
    xorq %r15, %r15          # i = 0
.L_D_i:
    cmpq %rbx, %r15
    jge .L_D_done

    # r8 = D + i*nl
    movq -80(%rbp), %rax
    movq %r15, %rcx
    imulq %r14, %rcx
    leaq (%rax,%rcx,8), %r8

    # r9 = tmp + i*nj
    movq -48(%rbp), %rax
    movq %r15, %rcx
    imulq %r12, %rcx
    leaq (%rax,%rcx,8), %r9

    xorq %r10, %r10          # l = 0
.L_D_l:
    cmpq %r14, %r10
    jge .L_D_l_done

    # sum = beta * D[i][l]
    movsd -96(%rbp), %xmm4
    mulsd (%r8,%r10,8), %xmm4

    xorq %r11, %r11          # j = 0
.L_D_j:
    cmpq %r12, %r11
    jge .L_D_j_done

    # sum += tmp[i][j] * C[j][l]
    movsd (%r9,%r11,8), %xmm0

    movq -72(%rbp), %rax
    movq %r11, %rcx
    imulq %r14, %rcx
    addq %r10, %rcx
    mulsd (%rax,%rcx,8), %xmm0

    addsd %xmm0, %xmm4

    incq %r11
    jmp .L_D_j
.L_D_j_done:

    movsd %xmm4, (%r8,%r10,8)
    incq %r10
    jmp .L_D_l
.L_D_l_done:

    incq %r15
    jmp .L_D_i
.L_D_done:

    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
