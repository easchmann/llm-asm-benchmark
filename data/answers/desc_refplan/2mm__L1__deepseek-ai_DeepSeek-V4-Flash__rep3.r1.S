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

    vbroadcastsd %xmm0, %ymm0   # alpha broadcast
    vbroadcastsd %xmm1, %ymm1   # beta broadcast

    # ---------- Phase 1: tmp = alpha * A * B ----------
    xorl %ebx, %ebx       # i = 0
.L1_i_loop:
    cmpq %rbx, %rdi
    jbe .L1_done

    # tmp[i] = alpha * A[i] * B
    leaq (%r8,%rbx,8), %r13   # tmp[i]
    leaq (%r9,%rbx,8), %r14   # A[i]

    # Zero tmp row
    movq %rsi, %rax
    andq $-4, %rax
    testq %rax, %rax
    jz .L1_zero_scalar
    xorl %ecx, %ecx
    vxorps %ymm4, %ymm4, %ymm4
.L1_zero_vec_loop:
    vmovupd %ymm4, (%r13,%rcx,8)
    addq $4, %rcx
    cmpq %rax, %rcx
    jb .L1_zero_vec_loop
.L1_zero_scalar:
    movq %rsi, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz .L1_k_loop
.L1_zero_scalar_loop:
    movq $0, (%r13,%rcx,8)
    decq %rcx
    jnz .L1_zero_scalar_loop

    # k loop
    xorl %ebp, %ebp
.L1_k_loop:
    cmpq %rdx, %rbp
    jae .L1_next_i

    # s = alpha * A[i][k]
    movsd (%r14,%rbp,8), %xmm5
    vbroadcastsd %xmm5, %ymm5
    vmulpd %ymm0, %ymm5, %ymm5

    # row k of B
    leaq (%r10,%rbp,8), %r15

    # vector part: j = 0,4,8,...
    movq %rsi, %rax
    andq $-4, %rax
    testq %rax, %rax
    jz .L1_tail_scalar
    xorl %ecx, %ecx
.L1_accum_vec_loop:
    vmovupd (%r15,%rcx,8), %ymm6
    vmulpd %ymm5, %ymm6, %ymm6
    vaddpd (%r13,%rcx,8), %ymm6, %ymm6
    vmovupd %ymm6, (%r13,%rcx,8)
    addq $4, %rcx
    cmpq %rax, %rcx
    jb .L1_accum_vec_loop

.L1_tail_scalar:
    movq %rsi, %rcx
    andq $3, %rcx
    testq %rcx, %rcx
    jz .L1_next_k
.L1_tail_scalar_loop:
    movsd (%r15,%rcx,8), %xmm6
    mulsd %xmm5, %xmm6
    addsd (%r13,%rcx,8), %xmm6
    movsd %xmm6, (%r13,%rcx,8)
    decq %rcx
    jnz .L1_tail_scalar_loop

.L1_next_k:
    incq %rbp
    jmp .L1_k_loop

.L1_next_i:
    incq %rbx
    jmp .L1_i_loop

.L1_done:

    # ---------- Phase 2: D = beta*D + tmp*C ----------
    xorl %ebx, %ebx       # i = 0
.L2_i_loop:
    cmpq %rbx, %rdi
    jbe .L2_done

    # D[i] = beta*D[i] + tmp[i]*C
    leaq (%r8,%rbx,8), %r13   # tmp[i]
    leaq (%r12,%rbx,8), %r14   # D[i]

    # Scale D row by beta
    movq %rcx, %rax
    andq $-4, %rax
    testq %rax, %rax
    jz .L2_scale_scalar
    xorl %edx, %edx
.L2_scale_vec_loop:
    vmovupd (%r14,%rdx,8), %ymm6
    vmulpd %ymm1, %ymm6, %ymm6
    vmovupd %ymm6, (%r14,%rdx,8)
    addq $4, %rdx
    cmpq %rax, %rdx
    jb .L2_scale_vec_loop
.L2_scale_scalar:
    movq %rcx, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .L2_j_loop
.L2_scale_scalar_loop:
    movsd (%r14,%rax,8), %xmm6
    mulsd %xmm1, %xmm6
    movsd %xmm6, (%r14,%rax,8)
    decq %rax
    jnz .L2_scale_scalar_loop

    # j loop
    xorl %ebp, %ebp
.L2_j_loop:
    cmpq %rsi, %rbp
    jae .L2_next_i

    # s = tmp[i][j]
    movsd (%r13,%rbp,8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    # row j of C
    leaq (%r11,%rbp,8), %r15

    # vector part: l = 0,4,8,...
    movq %rcx, %rax
    andq $-4, %rax
    testq %rax, %rax
    jz .L2_tail_scalar
    xorl %edx, %edx
.L2_acc_vec_loop:
    vmovupd (%r15,%rdx,8), %ymm6
    vmulpd %ymm5, %ymm6, %ymm6
    vaddpd (%r14,%rdx,8), %ymm6, %ymm6
    vmovupd %ymm6, (%r14,%rdx,8)
    addq $4, %rdx
    cmpq %rax, %rdx
    jb .L2_acc_vec_loop

.L2_tail_scalar:
    movq %rcx, %rax
    andq $3, %rax
    testq %rax, %rax
    jz .L2_next_j
.L2_tail_scalar_loop:
    movsd (%r15,%rax,8), %xmm6
    mulsd %xmm5, %xmm6
    addsd (%r14,%rax,8), %xmm6
    movsd %xmm6, (%r14,%rax,8)
    decq %rax
    jnz .L2_tail_scalar_loop

.L2_next_j:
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
