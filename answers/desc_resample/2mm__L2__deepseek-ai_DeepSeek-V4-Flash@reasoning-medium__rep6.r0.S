.text
.globl mm2
.type mm2, @function

mm2:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $48, %rsp

    # Save arguments
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl
    movsd %xmm0, -80(%rbp)   # alpha
    movsd %xmm1, -88(%rbp)   # beta
    movq %r8, %rbx           # tmp

    movq %r9, -48(%rbp)      # A
    movq 16(%rbp), %rax
    movq %rax, -56(%rbp)     # B
    movq 24(%rbp), %rax
    movq %rax, -64(%rbp)     # C
    movq 32(%rbp), %rax
    movq %rax, -72(%rbp)     # D

    # Broadcast beta for later use (ymm5)
    vbroadcastsd -88(%rbp), %ymm5

    # ============ Compute tmp = alpha A B ============
    xorl %r8d, %r8d          # i = 0
.L_outer_tmp:
    cmpq %r12, %r8
    jge .L_done_tmp

    # tmp_i = tmp + i*nj
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%rbx,%rax,8), %rdi

    # A_i = A + i*nk
    movq -48(%rbp), %rcx
    movq %r8, %rax
    imulq %r14, %rax
    leaq (%rcx,%rax,8), %r9

    # B base (kept in r11 throughout the loop)
    movq -56(%rbp), %r11

    # jj = 0
    xorl %edx, %edx
.L_jj_loop_tmp:
    movq %r13, %rax
    subq %rdx, %rax
    cmpq $4, %rax
    jl .L_scalar_rem_tmp

    # Vector part: 4 columns of B
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %r10d, %r10d        # k = 0
.L_k_loop_tmp:
    cmpq %r14, %r10
    jge .L_end_k_loop_tmp

    # t = alpha * A_i[k]
    vmovsd (%r9,%r10,8), %xmm1
    vmulsd -80(%rbp), %xmm1, %xmm1
    vbroadcastsd %xmm1, %ymm2

    # load B[k][jj..jj+3]
    movq %r10, %rax
    imulq %r13, %rax
    addq %rdx, %rax
    shlq $3, %rax
    vmovupd (%r11,%rax), %ymm3

    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    incq %r10
    jmp .L_k_loop_tmp
.L_end_k_loop_tmp:
    movq %rdx, %rax
    shlq $3, %rax
    vmovupd %ymm0, (%rdi,%rax)
    addq $4, %rdx
    jmp .L_jj_loop_tmp

.L_scalar_rem_tmp:
    cmpq %r13, %rdx
    jge .L_next_i_tmp

    # scalar remainder for one column
    vxorpd %xmm0, %xmm0, %xmm0
    xorl %r10d, %r10d        # k = 0
.L_scalar_k_loop_tmp:
    cmpq %r14, %r10
    jge .L_scalar_k_end_tmp

    vmovsd (%r9,%r10,8), %xmm1
    vmulsd -80(%rbp), %xmm1, %xmm1
    movq %r10, %rax
    imulq %r13, %rax
    addq %rdx, %rax
    shlq $3, %rax
    vmovsd (%r11,%rax), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %r10
    jmp .L_scalar_k_loop_tmp
.L_scalar_k_end_tmp:
    movq %rdx, %rax
    shlq $3, %rax
    vmovsd %xmm0, (%rdi,%rax)
    incq %rdx
    jmp .L_scalar_rem_tmp

.L_next_i_tmp:
    incq %r8
    jmp .L_outer_tmp
.L_done_tmp:

    # ============ D = tmp * C + beta * D ============
    movq -64(%rbp), %r10     # C base

    xorl %r8d, %r8d          # i = 0
.L_outer_second:
    cmpq %r12, %r8
    jge .L_done_second

    # D_i = D + i*nl
    movq -72(%rbp), %rax
    movq %r8, %rcx
    imulq %r15, %rcx
    shlq $3, %rcx
    addq %rax, %rcx
    movq %rcx, %rdi

    # tmp_i = tmp + i*nj
    movq %r8, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%rbx,%rax), %rsi

    xorl %edx, %edx          # l = 0
.L_l_loop_second:
    movq %r15, %rax
    subq %rdx, %rax
    cmpq $4, %rax
    jl .L_scalar_rem_second

    # beta * D_i[l..l+3]
    movq %rdx, %rax
    shlq $3, %rax
    vmovupd (%rdi,%rax), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0

    xorl %r9d, %r9d          # j = 0
.L_j_loop_second:
    cmpq %r13, %r9
    jge .L_end_j_second

    vmovsd (%rsi,%r9,8), %xmm1
    vbroadcastsd %xmm1, %ymm2

    movq %r9, %rax
    imulq %r15, %rax
    addq %rdx, %rax
    shlq $3, %rax
    vmovupd (%r10,%rax), %ymm3

    vmulpd %ymm3, %ymm2, %ymm4
    vaddpd %ymm4, %ymm0, %ymm0

    incq %r9
    jmp .L_j_loop_second
.L_end_j_second:
    movq %rdx, %rax
    shlq $3, %rax
    vmovupd %ymm0, (%rdi,%rax)
    addq $4, %rdx
    jmp .L_l_loop_second

.L_scalar_rem_second:
    cmpq %r15, %rdx
    jge .L_next_i_second

    # scalar for one column
    movq %rdx, %rax
    shlq $3, %rax
    vmovsd (%rdi,%rax), %xmm0
    vmulsd -88(%rbp), %xmm0, %xmm0

    xorl %r9d, %r9d          # j = 0
.L_scalar_j_loop_second:
    cmpq %r13, %r9
    jge .L_scalar_j_end_second

    vmovsd (%rsi,%r9,8), %xmm1
    movq %r9, %rax
    imulq %r15, %rax
    addq %rdx, %rax
    shlq $3, %rax
    vmovsd (%r10,%rax), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %r9
    jmp .L_scalar_j_loop_second
.L_scalar_j_end_second:
    movq %rdx, %rax
    shlq $3, %rax
    vmovsd %xmm0, (%rdi,%rax)
    incq %rdx
    jmp .L_scalar_rem_second

.L_next_i_second:
    incq %r8
    jmp .L_outer_second
.L_done_second:

    # Epilogue
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
