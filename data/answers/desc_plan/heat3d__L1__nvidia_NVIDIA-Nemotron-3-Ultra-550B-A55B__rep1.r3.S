.section .text
.globl heat3d
.type heat3d, @function

heat3d:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments: tsteps in %rdi, n in %rsi, A in %rdx, B in %rcx
    movq %rdi, %rbx       # tsteps
    movq %rsi, %rbp       # n
    movq %rdx, %r12       # A base
    movq %rcx, %r13       # B base

    # stride_j = n * 8
    movq %rbp, %r15
    salq $3, %r15
    # stride_i = n * stride_j
    movq %r15, %r14
    imulq %rbp, %r14

    # Load constants into YMM registers
    vbroadcastsd c_2(%rip), %ymm13
    vbroadcastsd c_0125(%rip), %ymm14

.L_tsteps_loop:
    # ===== Sweep 1: A -> B (src=%r12, dst=%r13) =====
    movq %r12, %rsi       # base_src_i for i=1 (A + stride_i)
    addq %r14, %rsi
    movq %r13, %rdi       # base_dst_i for i=1 (B + stride_i)
    addq %r14, %rdi
    movq $1, %r10         # i = 1
.L_i_loop_1:
    leaq (%rsi, %r15), %rcx   # base_src_ij for j=1
    leaq (%rdi, %r15), %r9    # base_dst_ij for j=1
    movq $1, %r11         # j = 1
.L_j_loop_1:
    movq %rbp, %r8
    subq $5, %r8          # %r8 = n-5 (vector loop limit)
    movq $1, %rax         # k = 1
    cmpq %r8, %rax
    jg .L_k_scalar_setup_1

.L_k_vec_loop_1:
    # Load center
    vmovupd (%rcx, %rax, 8), %ymm0
    # Load x_plus (i+1)
    leaq (%rcx, %r14), %rdx
    vmovupd (%rdx, %rax, 8), %ymm1
    # Load x_minus (i-1)
    movq %rcx, %rdx
    subq %r14, %rdx
    vmovupd (%rdx, %rax, 8), %ymm2
    # Load y_plus (j+1)
    leaq (%rcx, %r15), %rdx
    vmovupd (%rdx, %rax, 8), %ymm3
    # Load y_minus (j-1)
    movq %rcx, %rdx
    subq %r15, %rdx
    vmovupd (%rdx, %rax, 8), %ymm4
    # Load z_plus (k+1)
    vmovupd 8(%rcx, %rax, 8), %ymm5
    # Load z_minus (k-1)
    vmovupd -8(%rcx, %rax, 8), %ymm6

    # Compute stencil
    vmovapd %ymm0, %ymm7
    vmulpd %ymm13, %ymm7, %ymm7       # 2*center
    vaddpd %ymm2, %ymm1, %ymm1        # x_plus + x_minus
    vsubpd %ymm7, %ymm1, %ymm1        # x_diff
    vaddpd %ymm4, %ymm3, %ymm3        # y_plus + y_minus
    vsubpd %ymm7, %ymm3, %ymm3        # y_diff
    vaddpd %ymm6, %ymm5, %ymm5        # z_plus + z_minus
    vsubpd %ymm7, %ymm5, %ymm5        # z_diff
    vaddpd %ymm3, %ymm1, %ymm1        # x_diff + y_diff
    vaddpd %ymm5, %ymm1, %ymm1        # + z_diff
    vmulpd %ymm14, %ymm1, %ymm1       # 0.125 * sum_diff
    vaddpd %ymm0, %ymm1, %ymm0        # center + ...
    vmovupd %ymm0, (%r9, %rax, 8)     # store

    addq $4, %rax
    cmpq %r8, %rax
    jle .L_k_vec_loop_1

.L_k_scalar_setup_1:
    addq $3, %r8          # %r8 = n-2 (scalar loop limit)

.L_k_scalar_loop_1:
    cmpq %r8, %rax
    jg .L_k_scalar_done_1

    # Load center
    movsd (%rcx, %rax, 8), %xmm0
    # Load x_plus
    leaq (%rcx, %r14), %rdx
    movsd (%rdx, %rax, 8), %xmm1
    # Load x_minus
    movq %rcx, %rdx
    subq %r14, %rdx
    movsd (%rdx, %rax, 8), %xmm2
    # Load y_plus
    leaq (%rcx, %r15), %rdx
    movsd (%rdx, %rax, 8), %xmm3
    # Load y_minus
    movq %rcx, %rdx
    subq %r15, %rdx
    movsd (%rdx, %rax, 8), %xmm4
    # Load z_plus
    movsd 8(%rcx, %rax, 8), %xmm5
    # Load z_minus
    movsd -8(%rcx, %rax, 8), %xmm6

    # Compute stencil (scalar)
    movapd %xmm0, %xmm7
    mulsd c_2(%rip), %xmm7
    addsd %xmm2, %xmm1
    subsd %xmm7, %xmm1
    movapd %xmm0, %xmm7
    mulsd c_2(%rip), %xmm7
    addsd %xmm4, %xmm3
    subsd %xmm7, %xmm3
    movapd %xmm0, %xmm7
    mulsd c_2(%rip), %xmm7
    addsd %xmm6, %xmm5
    subsd %xmm7, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    mulsd c_0125(%rip), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r9, %rax, 8)

    incq %rax
    jmp .L_k_scalar_loop_1

.L_k_scalar_done_1:
    # Advance j
    addq %r15, %rcx
    addq %r15, %r9
    incq %r11
    # Check j <= n-2
    movq %rbp, %rax
    subq $2, %rax
    cmpq %rax, %r11
    jle .L_j_loop_1

    # Advance i
    addq %r14, %rsi
    addq %r14, %rdi
    incq %r10
    movq %rbp, %rax
    subq $2, %rax
    cmpq %rax, %r10
    jle .L_i_loop_1

    # ===== Sweep 2: B -> A (src=%r13, dst=%r12) =====
    movq %r13, %rsi       # base_src_i for i=1 (B + stride_i)
    addq %r14, %rsi
    movq %r12, %rdi       # base_dst_i for i=1 (A + stride_i)
    addq %r14, %rdi
    movq $1, %r10         # i = 1
.L_i_loop_2:
    leaq (%rsi, %r15), %rcx
    leaq (%rdi, %r15), %r9
    movq $1, %r11         # j = 1
.L_j_loop_2:
    movq %rbp, %r8
    subq $5, %r8
    movq $1, %rax
    cmpq %r8, %rax
    jg .L_k_scalar_setup_2

.L_k_vec_loop_2:
    vmovupd (%rcx, %rax, 8), %ymm0
    leaq (%rcx, %r14), %rdx
    vmovupd (%rdx, %rax, 8), %ymm1
    movq %rcx, %rdx
    subq %r14, %rdx
    vmovupd (%rdx, %rax, 8), %ymm2
    leaq (%rcx, %r15), %rdx
    vmovupd (%rdx, %rax, 8), %ymm3
    movq %rcx, %rdx
    subq %r15, %rdx
    vmovupd (%rdx, %rax, 8), %ymm4
    vmovupd 8(%rcx, %rax, 8), %ymm5
    vmovupd -8(%rcx, %rax, 8), %ymm6

    vmovapd %ymm0, %ymm7
    vmulpd %ymm13, %ymm7, %ymm7
    vaddpd %ymm2, %ymm1, %ymm1
    vsubpd %ymm7, %ymm1, %ymm1
    vaddpd %ymm4, %ymm3, %ymm3
    vsubpd %ymm7, %ymm3, %ymm3
    vaddpd %ymm6, %ymm5, %ymm5
    vsubpd %ymm7, %ymm5, %ymm5
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vmulpd %ymm14, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%r9, %rax, 8)

    addq $4, %rax
    cmpq %r8, %rax
    jle .L_k_vec_loop_2

.L_k_scalar_setup_2:
    addq $3, %r8

.L_k_scalar_loop_2:
    cmpq %r8, %rax
    jg .L_k_scalar_done_2

    movsd (%rcx, %rax, 8), %xmm0
    leaq (%rcx, %r14), %rdx
    movsd (%rdx, %rax, 8), %xmm1
    movq %rcx, %rdx
    subq %r14, %rdx
    movsd (%rdx, %rax, 8), %xmm2
    leaq (%rcx, %r15), %rdx
    movsd (%rdx, %rax, 8), %xmm3
    movq %rcx, %rdx
    subq %r15, %rdx
    movsd (%rdx, %rax, 8), %xmm4
    movsd 8(%rcx, %rax, 8), %xmm5
    movsd -8(%rcx, %rax, 8), %xmm6

    movapd %xmm0, %xmm7
    mulsd c_2(%rip), %xmm7
    addsd %xmm2, %xmm1
    subsd %xmm7, %xmm1
    movapd %xmm0, %xmm7
    mulsd c_2(%rip), %xmm7
    addsd %xmm4, %xmm3
    subsd %xmm7, %xmm3
    movapd %xmm0, %xmm7
    mulsd c_2(%rip), %xmm7
    addsd %xmm6, %xmm5
    subsd %xmm7, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    mulsd c_0125(%rip), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r9, %rax, 8)

    incq %rax
    jmp .L_k_scalar_loop_2

.L_k_scalar_done_2:
    addq %r15, %rcx
    addq %r15, %r9
    incq %r11
    movq %rbp, %rax
    subq $2, %rax
    cmpq %rax, %r11
    jle .L_j_loop_2

    addq %r14, %rsi
    addq %r14, %rdi
    incq %r10
    movq %rbp, %rax
    subq $2, %rax
    cmpq %rax, %r10
    jle .L_i_loop_2

    # End of two sweeps, decrement tsteps
    decq %rbx
    jnz .L_tsteps_loop

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size heat3d, .-heat3d

.section .rodata
.align 32
c_2:
    .double 2.0, 2.0, 2.0, 2.0
c_0125:
    .double 0.125, 0.125, 0.125, 0.125
