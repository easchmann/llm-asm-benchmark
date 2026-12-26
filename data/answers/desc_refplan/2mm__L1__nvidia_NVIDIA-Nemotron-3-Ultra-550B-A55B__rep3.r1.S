.globl mm2
.type mm2, @function
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq 56(%rsp), %r10   # B
    movq 64(%rsp), %r11   # C
    movq 72(%rsp), %r12   # D

    # Phase 1: tmp = alpha * A * B
    movq %rsi, %r11
    andq $-4, %r11        # r11 = nj_4

    movq %r8, %r13        # tmp_row
    movq %r9, %r14        # A_row

    xorq %rbx, %rbx       # i = 0
.L_phase1_i_loop:
    cmpq %rdi, %rbx
    jge .L_phase1_done

    vxorpd %ymm4, %ymm4, %ymm4
    xorq %rax, %rax
.L_zero_vec:
    cmpq %r11, %rax
    jge .L_zero_scalar
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    jmp .L_zero_vec
.L_zero_scalar:
    cmpq %rsi, %rax
    jge .L_zero_done
    vxorpd %xmm5, %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rax,8)
    incq %rax
    jmp .L_zero_scalar
.L_zero_done:

    xorq %rbp, %rbp       # k = 0
    movq %r10, %r15       # B_row
.L_k_loop:
    cmpq %rdx, %rbp
    jge .L_k_done

    vmovsd (%r14,%rbp,8), %xmm5
    vmulsd %xmm0, %xmm5, %xmm5
    vbroadcastsd %xmm5, %ymm2

    xorq %rax, %rax
.L_j_vec:
    cmpq %r11, %rax
    jge .L_j_scalar
    vmovupd (%r15,%rax,8), %ymm4
    vmovupd (%r13,%rax,8), %ymm6          # use ymm6 to avoid clobbering xmm5
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rax,8)
    addq $4, %rax
    jmp .L_j_vec
.L_j_scalar:
    cmpq %rsi, %rax
    jge .L_j_done
    vmovsd (%r15,%rax,8), %xmm4
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd (%r13,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    incq %rax
    jmp .L_j_scalar
.L_j_done:

    leaq (%r15,%rsi,8), %r15
    incq %rbp
    jmp .L_k_loop
.L_k_done:

    leaq (%r13,%rsi,8), %r13
    leaq (%r14,%rdx,8), %r14
    incq %rbx
    jmp .L_phase1_i_loop
.L_phase1_done:

    # Phase 2: D = beta * D + tmp * C
    movq 64(%rsp), %r11   # reload C base
    movq %rcx, %r9
    andq $-4, %r9         # r9 = nl_4

    vbroadcastsd %xmm1, %ymm3

    movq %r8, %r13        # tmp_row
    movq %r12, %r14       # D_row

    xorq %rbx, %rbx       # i = 0
.L_phase2_i_loop:
    cmpq %rdi, %rbx
    jge .L_phase2_done

    xorq %rax, %rax
.L_scale_vec:
    cmpq %r9, %rax
    jge .L_scale_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .L_scale_vec
.L_scale_scalar:
    cmpq %rcx, %rax
    jge .L_scale_done
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .L_scale_scalar
.L_scale_done:

    movq %r11, %r15       # C_row
    xorq %rbp, %rbp       # j = 0
.L_j_loop2:
    cmpq %rsi, %rbp
    jge .L_j_loop2_done

    vmovsd (%r13,%rbp,8), %xmm5
    vbroadcastsd %xmm5, %ymm2

    xorq %rax, %rax
.L_l_vec:
    cmpq %r9, %rax
    jge .L_l_scalar
    vmovupd (%r15,%rax,8), %ymm4
    vmovupd (%r14,%rax,8), %ymm6          # use ymm6 to avoid clobbering xmm5
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%r14,%rax,8)
    addq $4, %rax
    jmp .L_l_vec
.L_l_scalar:
    cmpq %rcx, %rax
    jge .L_l_done
    vmovsd (%r15,%rax,8), %xmm4
    vmulsd %xmm5, %xmm4, %xmm4
    vaddsd (%r14,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .L_l_scalar
.L_l_done:

    leaq (%r15,%rcx,8), %r15
    incq %rbp
    jmp .L_j_loop2
.L_j_loop2_done:

    leaq (%r13,%rsi,8), %r13
    leaq (%r14,%rcx,8), %r14
    incq %rbx
    jmp .L_phase2_i_loop
.L_phase2_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
