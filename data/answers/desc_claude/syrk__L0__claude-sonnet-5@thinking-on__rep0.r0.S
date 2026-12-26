    .globl syrk
    .text
syrk:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r12      # n
    movq %rsi, %r13      # m
    movq %rdx, %r14      # C
    movq %rcx, %r15      # A

    movq %r13, %rbp
    andq $-4, %rbp        # vec_limit = m & ~3

    xorq %r8, %r8         # i = 0
.Li_loop:
    cmpq %r12, %r8
    jge .Ldone

    movq %r8, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r9      # rowAi = A + i*m

    movq %r8, %rax
    imulq %r12, %rax
    leaq (%r14,%rax,8), %r10     # rowC_i = C + i*n

    xorq %rbx, %rbx       # j = 0
.Lj_loop:
    cmpq %r8, %rbx
    jg .Lj_done

    movq %rbx, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r11     # rowAj = A + j*m

    vxorpd %ymm4, %ymm4, %ymm4
    xorq %rcx, %rcx

.Lk_vec:
    cmpq %rbp, %rcx
    jge .Lk_vec_done
    vmovupd (%r9,%rcx,8), %ymm5
    vmovupd (%r11,%rcx,8), %ymm6
    vmulpd %ymm5, %ymm6, %ymm6
    vaddpd %ymm6, %ymm4, %ymm4
    addq $4, %rcx
    jmp .Lk_vec
.Lk_vec_done:
    vextractf128 $1, %ymm4, %xmm5
    vaddpd %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4

.Lk_scalar:
    cmpq %r13, %rcx
    jge .Lk_done
    vmovsd (%r9,%rcx,8), %xmm5
    vmovsd (%r11,%rcx,8), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    incq %rcx
    jmp .Lk_scalar
.Lk_done:
    vmulsd %xmm0, %xmm4, %xmm4    # alpha * dot
    vmovsd (%r10,%rbx,8), %xmm5   # C_old
    vmulsd %xmm1, %xmm5, %xmm5    # beta * C_old
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r10,%rbx,8)

    incq %rbx
    jmp .Lj_loop
.Lj_done:
    incq %r8
    jmp .Li_loop

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
