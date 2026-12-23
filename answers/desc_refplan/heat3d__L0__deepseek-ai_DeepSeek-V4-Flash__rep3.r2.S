    .text
    .globl heat3d
    .type heat3d, @function

    .section .rodata
    .align 32
.LC0:
    .double 0.125
    .double 0.125
    .double 0.125
    .double 0.125
    .text

heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    vzeroupper

    # rdi = tsteps → 2*tsteps half-steps
    addq %rdi, %rdi

    # Calculate 8*n*n for plane stride (in bytes)
    movq %rsi, %rax
    imulq %rax, %rax
    shlq $3, %rax
    movq %rax, %r15

    # Calculate vector end: r11 = 1 + ((n-2) & -4)
    leaq -2(%rsi), %rax
    andq $-4, %rax
    leaq 1(%rax), %r11

    # Broadcast 0.125
    vbroadcastsd .LC0(%rip), %ymm15

.Lhalf_step_loop:
    movq $1, %r8  # i
.Li_loop:
    leaq -1(%rsi), %rax
    cmpq %rax, %r8
    jge .Lnext_half

    movq $1, %r9  # j
.Lj_loop:
    leaq -1(%rsi), %rax
    cmpq %rax, %r9
    jge .Lnext_i

    # Compute byte offset = ((i*n + j)*n)*8
    movq %r8, %rax
    imulq %rsi, %rax
    addq %r9, %rax
    imulq %rsi, %rax
    shlq $3, %rax

    # Save the offset in r14
    movq %rax, %r14

    # Source pointers relative to rdx
    leaq (%rdx,%rax), %rbx    # centre
    subq %r15, %rbx           # i-1 line
    leaq (%rdx,%rax), %rbp    # centre
    addq %r15, %rbp           # i+1 line
    leaq (%rdx,%rax), %r12    # centre
    movq %rsi, %r10
    shlq $3, %r10
    subq %r10, %r12           # j-1 line
    leaq (%rdx,%rax), %r13    # centre
    addq %r10, %r13           # j+1 line
    leaq (%rdx,%rax), %rax    # centre

    # Destination pointer
    leaq (%rcx,%r14), %r14

    # Vector loop: k from 1 to r11-1 step 4
    movq $1, %r10
.Lk_vec:
    cmpq %r11, %r10
    jge .Lk_scalar

    vmovupd (%rax,%r10,8), %ymm0    # c

    # d_i = (i+1) - 2*c + (i-1)
    vmovupd (%rbp,%r10,8), %ymm1
    vsubpd %ymm0, %ymm1, %ymm1
    vmovupd (%rbx,%r10,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm0, %ymm0, %ymm2
    vsubpd %ymm2, %ymm1, %ymm1

    # d_j = (j+1) - 2*c + (j-1)
    vmovupd (%r13,%r10,8), %ymm2
    vsubpd %ymm0, %ymm2, %ymm2
    vmovupd (%r12,%r10,8), %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm0, %ymm0, %ymm3
    vsubpd %ymm3, %ymm2, %ymm2

    # d_k = (k+1) - 2*c + (k-1)
    vmovupd 8(%rax,%r10,8), %ymm3
    vsubpd %ymm0, %ymm3, %ymm3
    vmovupd -8(%rax,%r10,8), %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm0, %ymm0, %ymm4
    vsubpd %ymm4, %ymm3, %ymm3

    # result = ((0.125*d_i + 0.125*d_j) + 0.125*d_k) + c
    vmulpd %ymm15, %ymm1, %ymm1
    vmulpd %ymm15, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmulpd %ymm15, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%r14,%r10,8)
    addq $4, %r10
    jmp .Lk_vec

.Lk_scalar:
    movq %r11, %r10
.Lk_scalar_loop:
    leaq -1(%rsi), %rax
    cmpq %rax, %r10
    jge .Lnext_j

    # Scalar computation
    movq %r10, %rdi  # use rdi as offset

    # centre = rax (already at source+offset)
    movsd 0(%rax,%rdi,8), %xmm0   # c
    movsd 0(%rbp,%rdi,8), %xmm1   # i+1
    movsd 0(%rbx,%rdi,8), %xmm2   # i-1
    movsd 0(%r13,%rdi,8), %xmm3   # j+1
    movsd 0(%r12,%rdi,8), %xmm4   # j-1
    movsd 8(%rax,%rdi,8), %xmm5   # k+1
    movsd -8(%rax,%rdi,8), %xmm6  # k-1

    # d_i = (i+1) - 2*c + (i-1)
    vsubsd %xmm0, %xmm1, %xmm1
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm0, %xmm0, %xmm2
    vsubsd %xmm2, %xmm1, %xmm1

    # d_j = (j+1) - 2*c + (j-1)
    vsubsd %xmm0, %xmm3, %xmm3
    vaddsd %xmm4, %xmm3, %xmm3
    vaddsd %xmm0, %xmm0, %xmm4
    vsubsd %xmm4, %xmm3, %xmm3

    # d_k = (k+1) - 2*c + (k-1)
    vsubsd %xmm0, %xmm5, %xmm5
    vaddsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm0, %xmm0, %xmm6
    vsubsd %xmm6, %xmm5, %xmm5

    # result = ((0.125*d_i + 0.125*d_j) + 0.125*d_k) + c
    vmovsd .LC0(%rip), %xmm7
    vmulsd %xmm7, %xmm1, %xmm1
    vmulsd %xmm7, %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd %xmm7, %xmm5, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1
    vaddsd %xmm0, %xmm1, %xmm1

    movsd %xmm1, (%r14,%rdi,8)
    incq %r10
    jmp .Lk_scalar_loop

.Lnext_j:
    incq %r9
    jmp .Lj_loop

.Lnext_i:
    incq %r8
    jmp .Li_loop

.Lnext_half:
    xchgq %rdx, %rcx
    decq %rdi
    jnz .Lhalf_step_loop

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
    .size heat3d, .-heat3d
