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
    movq %rdx, %r12       # A
    movq %rcx, %r13       # B

    # stride_j = n * 8
    movq %rbp, %r15
    salq $3, %r15
    # stride_i = n * stride_j
    movq %r15, %r14
    imulq %rbp, %r14

    # max_k_off_vec = (n-5)*8
    movq %rbp, %r8
    subq $5, %r8
    salq $3, %r8

    # Load constants
    vbroadcastsd c_2(%rip), %ymm13
    vbroadcastsd c_0125(%rip), %ymm14

.L_tsteps_loop:
    # ===== Sweep 1: A -> B (src=%r12, dst=%r13) =====
    movq %r12, %rax
    movq %r13, %rdx
    leaq (%rax, %r14), %rsi
    leaq (%rdx, %r14), %rdi
    movq $1, %r10
.L_i_loop_1:
    leaq (%rsi, %r15), %rcx
    leaq (%rdi, %r15), %r9
    movq $1, %r11
.L_j_loop_1:
    movq $8, %rax
    cmpq $8, %r8
    jl .L_k_scalar_setup_1
.L_k_vec_loop_1:
    cmpq %r8, %rax
    jg .L_k_scalar_setup_1
    vmovupd (%rcx, %rax), %ymm0
    vmovupd 8(%rcx, %rax), %ymm5
    vmovupd -8(%rcx, %rax), %ymm6
    leaq (%rcx, %r14), %rdx
    vmovupd (%rdx, %rax), %ymm1
    movq %rcx, %rdx
    subq %r14, %rdx
    vmovupd (%rdx, %rax), %ymm2
    leaq (%rcx, %r15), %rdx
    vmovupd (%rdx, %rax), %ymm3
    movq %rcx, %rdx
    subq %r15, %rdx
    vmovupd (%rdx, %rax), %ymm4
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
    vmovupd %ymm0, (%r9, %rax)
    addq $32, %rax
    jmp .L_k_vec_loop_1
.L_k_scalar_setup_1:
    movq %rax, %rdx
    shrq $3, %rdx
    leaq -2(%rbp), %rax
.L_k_scalar_loop_1:
    cmpq %rax, %rdx
    jg .L_k_scalar_done_1
    movsd (%rcx, %rdx, 8), %xmm0
    leaq (%rcx, %r14), %r8
    movsd (%r8, %rdx, 8), %xmm1
    movq %rcx, %r8
    subq %r14, %r8
    movsd (%r8, %rdx, 8), %xmm2
    leaq (%rcx, %r15), %r8
    movsd (%r8, %rdx, 8), %xmm3
    movq %rcx, %r8
    subq %r15, %r8
    movsd (%r8, %rdx, 8), %xmm4
    movsd 8(%rcx, %rdx, 8), %xmm5
    movsd -8(%rcx, %rdx, 8), %xmm6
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
    movsd %xmm1, (%r9, %rdx, 8)
    incq %rdx
    jmp .L_k_scalar_loop_1
.L_k_scalar_done_1:
    addq %r15, %rcx
    addq %r15, %r9
    incq %r11
    leaq -2(%rbp), %rax
    cmpq %rax, %r11
    jle .L_j_loop_1
    addq %r14, %rsi
    addq %r14, %rdi
    incq %r10
    leaq -2(%rbp), %rax
    cmpq %rax, %r10
    jle .L_i_loop_1

    # ===== Sweep 2: B -> A (src=%r13, dst=%r12) =====
    movq %r13, %rax
    movq %r12, %rdx
    leaq (%rax, %r14), %rsi
    leaq (%rdx, %r14), %rdi
    movq $1, %r10
.L_i_loop_2:
    leaq (%rsi, %r15), %rcx
    leaq (%rdi, %r15), %r9
    movq $1, %r11
.L_j_loop_2:
    movq $8, %rax
    cmpq $8, %r8
    jl .L_k_scalar_setup_2
.L_k_vec_loop_2:
    cmpq %r8, %rax
    jg .L_k_scalar_setup_2
    vmovupd (%rcx, %rax), %ymm0
    vmovupd 8(%rcx, %rax), %ymm5
    vmovupd -8(%rcx, %rax), %ymm6
    leaq (%rcx, %r14), %rdx
    vmovupd (%rdx, %rax), %ymm1
    movq %rcx, %rdx
    subq %r14, %rdx
    vmovupd (%rdx, %rax), %ymm2
    leaq (%rcx, %r15), %rdx
    vmovupd (%rdx, %rax), %ymm3
    movq %rcx, %rdx
    subq %r15, %rdx
    vmovupd (%rdx, %rax), %ymm4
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
    vmovupd %ymm0, (%r9, %rax)
    addq $32, %rax
    jmp .L_k_vec_loop_2
.L_k_scalar_setup_2:
    movq %rax, %rdx
    shrq $3, %rdx
    leaq -2(%rbp), %rax
.L_k_scalar_loop_2:
    cmpq %rax, %rdx
    jg .L_k_scalar_done_2
    movsd (%rcx, %rdx, 8), %xmm0
    leaq (%rcx, %r14), %r8
    movsd (%r8, %rdx, 8), %xmm1
    movq %rcx, %r8
    subq %r14, %r8
    movsd (%r8, %rdx, 8), %xmm2
    leaq (%rcx, %r15), %r8
    movsd (%r8, %rdx, 8), %xmm3
    movq %rcx, %r8
    subq %r15, %r8
    movsd (%r8, %rdx, 8), %xmm4
    movsd 8(%rcx, %rdx, 8), %xmm5
    movsd -8(%rcx, %rdx, 8), %xmm6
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
    movsd %xmm1, (%r9, %rdx, 8)
    incq %rdx
    jmp .L_k_scalar_loop_2
.L_k_scalar_done_2:
    addq %r15, %rcx
    addq %r15, %r9
    incq %r11
    leaq -2(%rbp), %rax
    cmpq %rax, %r11
    jle .L_j_loop_2
    addq %r14, %rsi
    addq %r14, %rdi
    incq %r10
    leaq -2(%rbp), %rax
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
