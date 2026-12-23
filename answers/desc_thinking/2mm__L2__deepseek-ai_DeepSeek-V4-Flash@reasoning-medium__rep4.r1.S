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

    movq %rdi, %rbx
    movq %rsi, %r12
    movq %rdx, %r13
    movq %rcx, %r14
    movq 16(%rbp), %r10
    movq 24(%rbp), %r11
    movq 32(%rbp), %r15

    vmovapd %xmm0, %xmm12
    vmovapd %xmm1, %xmm13
    vxorpd %ymm14, %ymm14, %ymm14

    movq %r8, %rax
    xorl %esi, %esi
.L_zero_i:
    cmpq %rsi, %rbx
    jle .L_zero_done
    xorl %ecx, %ecx
.L_zero_j:
    cmpq %rcx, %r12
    jle .L_zero_j_done
    leaq 4(%rcx), %rdx
    cmpq %r12, %rdx
    jg .L_zero_j_scalar
    vmovupd %ymm14, (%rax,%rcx,8)
    addq $4, %rcx
    jmp .L_zero_j
.L_zero_j_scalar:
    vmovsd %xmm14, (%rax,%rcx,8)
    incq %rcx
    jmp .L_zero_j
.L_zero_j_done:
    movq %r12, %rdx
    shlq $3, %rdx
    addq %rdx, %rax
    incq %rsi
    jmp .L_zero_i
.L_zero_done:

    xorl %edi, %edi
.L_acc_i:
    cmpq %rdi, %rbx
    jle .L_acc_i_done
    movq %r12, %rax
    imulq %rdi, %rax
    shlq $3, %rax
    addq %r8, %rax

    xorl %esi, %esi
.L_acc_k:
    cmpq %rsi, %r13
    jle .L_acc_k_done

    movq %r13, %rcx
    imulq %rdi, %rcx
    addq %rsi, %rcx
    shlq $3, %rcx
    vmovsd (%r9,%rcx), %xmm0
    vmulsd %xmm12, %xmm0, %xmm0

    vxorpd %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    je .L_acc_k_skip

    vbroadcastsd %xmm0, %ymm2
    xorl %edx, %edx
.L_acc_j:
    cmpq %rdx, %r12
    jle .L_acc_j_done
    leaq 4(%rdx), %rcx
    cmpq %r12, %rcx
    jg .L_acc_j_scalar

    movq %r12, %rcx
    imulq %rsi, %rcx
    addq %rdx, %rcx
    shlq $3, %rcx
    vmovupd (%r10,%rcx), %ymm1
    vmulpd %ymm2, %ymm1, %ymm1
    vmovupd (%rax,%rdx,8), %ymm3
    vaddpd %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rax,%rdx,8)
    addq $4, %rdx
    jmp .L_acc_j

.L_acc_j_scalar:
    movq %r12, %rcx
    imulq %rsi, %rcx
    addq %rdx, %rcx
    shlq $3, %rcx
    vmovsd (%r10,%rcx), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rax,%rdx,8), %xmm3
    vaddsd %xmm1, %xmm3, %xmm3
    vmovsd %xmm3, (%rax,%rdx,8)
    incq %rdx
    jmp .L_acc_j

.L_acc_j_done:
.L_acc_k_skip:
    incq %rsi
    jmp .L_acc_k
.L_acc_k_done:
    incq %rdi
    jmp .L_acc_i
.L_acc_i_done:

    vbroadcastsd %xmm13, %ymm3
    movq %r15, %rax
    xorl %edi, %edi
.L_scale_i:
    cmpq %rdi, %rbx
    jle .L_scale_i_done
    xorl %esi, %esi
.L_scale_l:
    cmpq %rsi, %r14
    jle .L_scale_l_done
    leaq 4(%rsi), %rcx
    cmpq %r14, %rcx
    jg .L_scale_l_scalar
    vmovupd (%rax,%rsi,8), %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%rsi,8)
    addq $4, %rsi
    jmp .L_scale_l
.L_scale_l_scalar:
    vmovsd (%rax,%rsi,8), %xmm0
    vmulsd %xmm13, %xmm0, %xmm0
    vmovsd %xmm0, (%rax,%rsi,8)
    incq %rsi
    jmp .L_scale_l
.L_scale_l_done:
    movq %r14, %rcx
    shlq $3, %rcx
    addq %rcx, %rax
    incq %rdi
    jmp .L_scale_i
.L_scale_i_done:

    xorl %edi, %edi
.L_final_i:
    cmpq %rdi, %rbx
    jle .L_final_i_done

    movq %r14, %rax
    imulq %rdi, %rax
    shlq $3, %rax
    addq %r15, %rax

    xorl %esi, %esi
.L_final_j:
    cmpq %rsi, %r12
    jle .L_final_j_done

    movq %r12, %rcx
    imulq %rdi, %rcx
    addq %rsi, %rcx
    shlq $3, %rcx
    vmovsd (%r8,%rcx), %xmm0

    vxorpd %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    je .L_final_j_skip

    vbroadcastsd %xmm0, %ymm2

    movq %r14, %rcx
    imulq %rsi, %rcx
    shlq $3, %rcx
    leaq (%r11,%rcx), %r9

    xorl %edx, %edx
.L_final_l:
    cmpq %rdx, %r14
    jle .L_final_l_done
    leaq 4(%rdx), %rcx
    cmpq %r14, %rcx
    jg .L_final_l_scalar

    vmovupd (%rax,%rdx,8), %ymm0
    vmovupd (%r9,%rdx,8), %ymm1
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%rdx,8)
    addq $4, %rdx
    jmp .L_final_l

.L_final_l_scalar:
    vmovsd (%rax,%rdx,8), %xmm0
    vmovsd (%r9,%rdx,8), %xmm1
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rax,%rdx,8)
    incq %rdx
    jmp .L_final_l

.L_final_l_done:
.L_final_j_skip:
    incq %rsi
    jmp .L_final_j
.L_final_j_done:
    incq %rdi
    jmp .L_final_i
.L_final_i_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm2, .-mm2
