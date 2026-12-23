.globl mm2
.text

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
    xorl %ebx, %ebx
.L1_i_loop:
    cmpq %rdi, %rbx
    jge .L1_done

    # r13 = &tmp[i][0]
    movq %rsi, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %r8, %rax
    movq %rax, %r13

    # r14 = &A[i][0]
    movq %rdx, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %r9, %rax
    movq %rax, %r14

    # Zero tmp row
    vxorps %ymm6, %ymm6, %ymm6
    xorl %ecx, %ecx
    movq %rsi, %r15
    andq $-4, %r15
.L1_zero_vec:
    cmpq %r15, %rcx
    jge .L1_zero_scalar
    vmovupd %ymm6, (%r13,%rcx,8)
    addq $4, %rcx
    jmp .L1_zero_vec
.L1_zero_scalar:
    cmpq %rsi, %rcx
    jge .L1_zero_done
    movq $0, (%r13,%rcx,8)
    incq %rcx
    jmp .L1_zero_scalar
.L1_zero_done:

    xorl %ebp, %ebp
.L1_k_loop:
    cmpq %rdx, %rbp
    jge .L1_next_i

    # s = alpha * A[i][k]
    movsd (%r14,%rbp,8), %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vbroadcastsd %xmm4, %ymm3

    # r15 = &B[k][0]
    movq %rsi, %rax
    imulq %rbp, %rax
    shlq $3, %rax
    addq %r10, %rax
    movq %rax, %r15

    xorl %ecx, %ecx
    movq %rsi, %r9
    andq $-4, %r9
.L1_j_vec:
    cmpq %r9, %rcx
    jge .L1_j_scalar
    vmovupd (%r15,%rcx,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd (%r13,%rcx,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rcx,8)
    addq $4, %rcx
    jmp .L1_j_vec
.L1_j_scalar:
    cmpq %rsi, %rcx
    jge .L1_j_done
    movsd (%r15,%rcx,8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm4
    movsd (%r13,%rcx,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    movsd %xmm5, (%r13,%rcx,8)
    incq %rcx
    jmp .L1_j_scalar
.L1_j_done:

    incq %rbp
    jmp .L1_k_loop

.L1_next_i:
    incq %rbx
    jmp .L1_i_loop
.L1_done:

    # Phase 2: D = beta * D + tmp * C
    vbroadcastsd %xmm1, %ymm3   # beta broadcast
    xorl %ebx, %ebx
.L2_i_loop:
    cmpq %rdi, %rbx
    jge .L2_done

    # r14 = &D[i][0]
    movq %rcx, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %r12, %rax
    movq %rax, %r14

    # r13 = &tmp[i][0]
    movq %rsi, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    addq %r8, %rax
    movq %rax, %r13

    # Scale D row by beta
    xorl %eax, %eax
    movq %rcx, %r15
    andq $-4, %r15
.L2_scale_vec:
    cmpq %r15, %rax
    jge .L2_scale_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_scale_vec
.L2_scale_scalar:
    cmpq %rcx, %rax
    jge .L2_scale_done
    movsd (%r14,%rax,8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm4
    movsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .L2_scale_scalar
.L2_scale_done:

    xorl %ebp, %ebp
.L2_j_loop:
    cmpq %rsi, %rbp
    jge .L2_next_i

    # broadcast tmp[i][j]
    movsd (%r13,%rbp,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # r15 = &C[j][0]
    movq %rcx, %rax
    imulq %rbp, %rax
    shlq $3, %rax
    addq %r11, %rax
    movq %rax, %r15

    xorl %eax, %eax
    movq %rcx, %r9
    andq $-4, %r9
.L2_l_vec:
    cmpq %r9, %rax
    jge .L2_l_scalar
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vmovupd (%r14,%rax,8), %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_l_vec
.L2_l_scalar:
    cmpq %rcx, %rax
    jge .L2_l_done
    movsd (%r15,%rax,8), %xmm5
    vmulsd %xmm5, %xmm4, %xmm5
    movsd (%r14,%rax,8), %xmm6
    vaddsd %xmm5, %xmm6, %xmm6
    movsd %xmm6, (%r14,%rax,8)
    incq %rax
    jmp .L2_l_scalar
.L2_l_done:

    incq %rbp
    jmp .L2_j_loop

.L2_next_i:
    incq %rbx
    jmp .L2_i_loop
.L2_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
