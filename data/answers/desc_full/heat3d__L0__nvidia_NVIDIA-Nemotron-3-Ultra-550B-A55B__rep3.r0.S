.section .rodata
.align 32
c0125:
    .double 0.125
c6:
    .double 6.0

.section .text
.globl heat3d
.type heat3d, @function

.macro DO_PHASE SRC DST
    mov \SRC, %r8
    mov \DST, %r9
    add %r15, %r8
    add %r15, %r9
    mov %rbp, %rax
    sub $2, %rax
.L_i_loop_\@:
    mov %r8, %rsi
    mov %r9, %rdi
    add %r14, %rsi
    add %r14, %rdi
    mov %rbp, %rcx
    sub $2, %rcx
.L_j_loop_\@:
    push %rax
    push %rcx
    lea 8(%rsi), %rdx
    lea 8(%rdi), %rax
    mov %rbp, %rcx
    sub $2, %rcx
    push %rcx
    shr $2, %rcx
    jrcxz .L_k_scalar_\@
.L_k_vec_loop_\@:
    vmovupd (%rdx), %ymm0
    vmovupd -8(%rdx), %ymm1
    vmovupd 8(%rdx), %ymm2
    vmovupd (%rdx,%r10), %ymm3
    vmovupd (%rdx,%r14), %ymm4
    vmovupd (%rdx,%r11), %ymm5
    vmovupd (%rdx,%r15), %ymm6
    vaddpd %ymm2, %ymm1, %ymm7
    vaddpd %ymm4, %ymm3, %ymm8
    vaddpd %ymm6, %ymm5, %ymm9
    vaddpd %ymm8, %ymm7, %ymm7
    vaddpd %ymm9, %ymm7, %ymm7
    vmulpd %ymm0, %ymm12, %ymm8
    vsubpd %ymm8, %ymm7, %ymm7
    vmulpd %ymm10, %ymm7, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7
    vmovupd %ymm7, (%rax)
    add $32, %rdx
    add $32, %rax
    dec %rcx
    jnz .L_k_vec_loop_\@
.L_k_scalar_\@:
    pop %rcx
    and $3, %rcx
    jz .L_k_done_\@
.L_k_scalar_loop_\@:
    vmovsd (%rdx), %xmm0
    vmovsd -8(%rdx), %xmm1
    vmovsd 8(%rdx), %xmm2
    vmovsd (%rdx,%r10), %xmm3
    vmovsd (%rdx,%r14), %xmm4
    vmovsd (%rdx,%r11), %xmm5
    vmovsd (%rdx,%r15), %xmm6
    vaddsd %xmm2, %xmm1, %xmm7
    vaddsd %xmm4, %xmm3, %xmm8
    vaddsd %xmm6, %xmm5, %xmm9
    vaddsd %xmm8, %xmm7, %xmm7
    vaddsd %xmm9, %xmm7, %xmm7
    vmulsd c6(%rip), %xmm0, %xmm8
    vsubsd %xmm8, %xmm7, %xmm7
    vmulsd c0125(%rip), %xmm7, %xmm7
    vaddsd %xmm0, %xmm7, %xmm7
    vmovsd %xmm7, (%rax)
    add $8, %rdx
    add $8, %rax
    dec %rcx
    jnz .L_k_scalar_loop_\@
.L_k_done_\@:
    pop %rcx
    pop %rax
    add %r14, %rsi
    add %r14, %rdi
    dec %rcx
    jnz .L_j_loop_\@
    add %r15, %r8
    add %r15, %r9
    dec %rax
    jnz .L_i_loop_\@
.endm

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %rbx        # tsteps
    mov %rsi, %rbp        # n
    mov %rdx, %r12        # A
    mov %rcx, %r13        # B

    # stride_j = n * 8
    mov %rbp, %rax
    shl $3, %rax
    mov %rax, %r14

    # stride_i = n * n * 8
    mov %rbp, %rax
    imul %rbp, %rax
    shl $3, %rax
    mov %rax, %r15

    # negative strides
    mov %r14, %r10
    neg %r10
    mov %r15, %r11
    neg %r11

    # constants
    vbroadcastsd c0125(%rip), %ymm10
    vbroadcastsd c6(%rip), %ymm12

    test %rbx, %rbx
    jz .L_end

.L_tstep_loop:
    DO_PHASE %r12, %r13   # A -> B
    DO_PHASE %r13, %r12   # B -> A
    dec %rbx
    jnz .L_tstep_loop

.L_end:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size heat3d, .-heat3d
