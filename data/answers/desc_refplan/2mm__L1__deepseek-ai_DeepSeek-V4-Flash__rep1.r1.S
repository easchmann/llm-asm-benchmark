    .text
    .globl mm2

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load B, C, D from stack (after 6 pushes = 48 bytes)
    movq 56(%rsp), %r10    # B
    movq 64(%rsp), %r11    # C
    movq 72(%rsp), %r12    # D

    # Save nl in a callee-saved register for phase 2
    movq %rcx, %rbp        # rbp = nl (save for later)

    # Phase 1: tmp = alpha * A * B
    xorl %ebx, %ebx               # i = 0
.L1_i_loop:
    cmpq %rbx, %rdi
    jle .L1_done

    # prepare pointers for row i
    # tmp_row = tmp + i*nj
    movq %rbx, %rax
    imulq %rsi, %rax
    leaq (%r8,%rax,8), %r13       # r13 = &tmp[i][0]

    # A_row = A + i*nk
    movq %rbx, %rax
    imulq %rdx, %rax
    leaq (%r9,%rax,8), %r14       # r14 = &A[i][0]

    # zero tmp row (vector and scalar)
    xorl %eax, %eax
.L1_zero_v:
    leaq -4(%rsi), %rcx
    cmpq %rcx, %rax
    jg .L1_zero_tail
    vxorpd %ymm4, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    jmp .L1_zero_v
.L1_zero_tail:
    cmpq %rsi, %rax
    jge .L1_zero_done
    vxorpd %xmm4, %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    incq %rax
    jmp .L1_zero_tail
.L1_zero_done:

    # k loop
    xorl %ebp, %ebp               # k = 0
.L1_k_loop:
    cmpq %rdx, %rbp
    jge .L1_next_i

    # load A[i][k]
    movsd (%r14,%rbp,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2    # alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2

    # B_row = B + k*nj
    movq %rbp, %rax
    imulq %rsi, %rax
    leaq (%r10,%rax,8), %r15      # r15 = &B[k][0]

    # vector j loop
    xorl %eax, %eax
    movq %rsi, %rcx
    andq $-4, %rcx                # rcx = nj & ~3
.L1_j_v:
    cmpq %rcx, %rax
    jge .L1_j_tail
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%rax,8)
    addq $4, %rax
    jmp .L1_j_v
.L1_j_tail:
    cmpq %rsi, %rax
    jge .L1_j_done
    movsd (%r15,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    movsd (%r13,%rax,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rax,8)
    incq %rax
    jmp .L1_j_tail
.L1_j_done:

    incq %rbp
    jmp .L1_k_loop

.L1_next_i:
    incq %rbx
    jmp .L1_i_loop
.L1_done:

    # Restore nl from saved register
    movq %rbp, %rcx               # rcx = nl

    # Phase 2: D = beta * D + tmp * C
    xorl %ebx, %ebx               # i = 0
.L2_i_loop:
    cmpq %rdi, %rbx
    jge .L2_done

    # D_row = D + i*nl
    movq %rbx, %rax
    imulq %rcx, %rax
    leaq (%r12,%rax,8), %r14      # r14 = &D[i][0]

    # tmp_row = tmp + i*nj
    movq %rbx, %rax
    imulq %rsi, %rax
    leaq (%r8,%rax,8), %r13       # r13 = &tmp[i][0]

    # scale D row by beta
    vbroadcastsd %xmm1, %ymm3
    xorl %eax, %eax
.L2_scale_v:
    leaq -4(%rcx), %rdx
    cmpq %rdx, %rax
    jg .L2_scale_tail
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_scale_v
.L2_scale_tail:
    cmpq %rcx, %rax
    jge .L2_scale_done
    movsd (%r14,%rax,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .L2_scale_tail
.L2_scale_done:

    # j loop over tmp row
    xorl %ebp, %ebp               # j = 0
.L2_j_loop:
    cmpq %rsi, %rbp
    jge .L2_next_i

    movsd (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C_row = C + j*nl
    movq %rbp, %rax
    imulq %rcx, %rax
    leaq (%r11,%rax,8), %r15      # r15 = &C[j][0]

    # l vector loop
    xorl %eax, %eax
    movq %rcx, %rdx
    andq $-4, %rdx
.L2_l_v:
    cmpq %rdx, %rax
    jge .L2_l_tail
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%r14,%rax,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq $4, %rax
    jmp .L2_l_v
.L2_l_tail:
    cmpq %rcx, %rax
    jge .L2_l_done
    movsd (%r15,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    movsd (%r14,%rax,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r14,%rax,8)
    incq %rax
    jmp .L2_l_tail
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
