    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments
    movq %rdi, %rbx          # ni
    movq %rsi, %r14          # nj
    movq %rdx, %rbp          # nk
    movq %rcx, %r10          # nl
    movq %r8, %r12           # tmp
    movq %r9, %r13           # A

    # Load B, C, D from stack (offset 56,64,72 after 6 pushes)
    movq 56(%rsp), %r9      # B
    movq 64(%rsp), %r11     # C
    movq 72(%rsp), %r15     # D

    vmovapd %xmm0, %xmm12   # alpha
    vmovapd %xmm1, %xmm13   # beta

    # Phase 1: tmp = alpha * A * B
    xorl %edi, %edi         # i = 0
.Lp1_i:
    cmpq %rbx, %rdi
    jge .Lp2_start

    # tmp_row = tmp + i*nj
    movq %rdi, %rax
    imulq %r14, %rax
    leaq (%r12,%rax,8), %r8

    # A_row = A + i*nk
    movq %rdi, %rax
    imulq %rbp, %rax
    leaq (%r13,%rax,8), %rsi

    # zero tmp row
    movq %r14, %rdx
    andq $-4, %rdx
    xorl %ecx, %ecx
.Lp1_zero_vec:
    cmpq %rdx, %rcx
    jge .Lp1_zero_scalar_setup
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rcx,8)
    addq $4, %rcx
    jmp .Lp1_zero_vec
.Lp1_zero_scalar_setup:
    movq %r14, %rdx
.Lp1_zero_scalar:
    cmpq %rdx, %rcx
    jge .Lp1_zero_done
    movq $0, (%r8,%rcx,8)
    incq %rcx
    jmp .Lp1_zero_scalar
.Lp1_zero_done:

    # k = 0
    xorl %ebp, %ebp
.Lp1_k:
    cmpq %rbp, %rbp
    jle .Lp1_k_loop
    jmp .Lp1_next_i
.Lp1_k_loop:
    # s = alpha * A[i][k]
    movq %rsi, %rax
    movq %rbp, %rcx
    leaq (%rax,%rcx,8), %rax
    vmovsd (%rax), %xmm0
    vmulsd %xmm12, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm2

    # B_row = B + k*nj
    movq %r9, %rax
    movq %rbp, %rcx
    imulq %r14, %rcx
    leaq (%rax,%rcx,8), %rax

    # vector inner
    movq %r14, %rdx
    andq $-4, %rdx
    xorl %ecx, %ecx
.Lp1_inner_vec:
    cmpq %rdx, %rcx
    jge .Lp1_inner_scalar_setup
    vmovupd (%rax,%rcx,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%r8,%rcx,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r8,%rcx,8)
    addq $4, %rcx
    jmp .Lp1_inner_vec
.Lp1_inner_scalar_setup:
    movq %r14, %rdx
.Lp1_inner_scalar:
    cmpq %rdx, %rcx
    jge .Lp1_k_inc
    vmovsd (%rax,%rcx,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vmovsd (%r8,%rcx,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r8,%rcx,8)
    incq %rcx
    jmp .Lp1_inner_scalar
.Lp1_k_inc:
    incq %rbp
    jmp .Lp1_k

.Lp1_next_i:
    incq %rdi
    jmp .Lp1_i

.Lp2_start:
    # Phase 2: D = beta*D + tmp*C
    xorl %edi, %edi         # i = 0
.Lp2_i:
    cmpq %rbx, %rdi
    jge .Ldone

    # tmp_row = tmp + i*nj
    movq %rdi, %rax
    imulq %r14, %rax
    leaq (%r12,%rax,8), %r8

    # D_row = D + i*nl
    movq %rdi, %rax
    imulq %r10, %rax
    leaq (%r15,%rax,8), %r15   # now r15 = D_row

    # scale D_row by beta
    vbroadcastsd %xmm13, %ymm4
    movq %r10, %rdx
    andq $-4, %rdx
    xorl %ecx, %ecx
.Lp2_beta_vec:
    cmpq %rdx, %rcx
    jge .Lp2_beta_scalar_setup
    vmovupd (%r15,%rcx,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r15,%rcx,8)
    addq $4, %rcx
    jmp .Lp2_beta_vec
.Lp2_beta_scalar_setup:
    movq %r10, %rdx
.Lp2_beta_scalar:
    cmpq %rdx, %rcx
    jge .Lp2_beta_done
    vmovsd (%r15,%rcx,8), %xmm5
    vmulsd %xmm13, %xmm5, %xmm5
    vmovsd %xmm5, (%r15,%rcx,8)
    incq %rcx
    jmp .Lp2_beta_scalar
.Lp2_beta_done:

    # j loop
    xorl %ebp, %ebp         # j = 0
.Lp2_j:
    cmpq %r14, %rbp
    jge .Lp2_next_i

    # broadcast tmp[i][j]
    vmovsd (%r8,%rbp,8), %xmm0
    vbroadcastsd %xmm0, %ymm2

    # C_row = C + j*nl
    movq %r11, %rax
    movq %rbp, %rcx
    imulq %r10, %rcx
    leaq (%rax,%rcx,8), %rax

    # vector l loop
    movq %r10, %rdx
    andq $-4, %rdx
    xorl %ecx, %ecx
.Lp2_inner_vec:
    cmpq %rdx, %rcx
    jge .Lp2_inner_scalar_setup
    vmovupd (%rax,%rcx,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%r15,%rcx,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r15,%rcx,8)
    addq $4, %rcx
    jmp .Lp2_inner_vec
.Lp2_inner_scalar_setup:
    movq %r10, %rdx
.Lp2_inner_scalar:
    cmpq %rdx, %rcx
    jge .Lp2_j_inc
    vmovsd (%rax,%rcx,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vmovsd (%r15,%rcx,8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r15,%rcx,8)
    incq %rcx
    jmp .Lp2_inner_scalar
.Lp2_j_inc:
    incq %rbp
    jmp .Lp2_j

.Lp2_next_i:
    incq %rdi
    jmp .Lp2_i

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
