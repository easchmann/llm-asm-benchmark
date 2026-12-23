    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    add %rdi, %rdi              # rdi = 2 * tsteps half-steps (A->B, B->A, ...)

    mov %rsi, %rax
    imul %rsi, %rax
    lea (,%rax,8), %r15         # r15 = 8*n*n = bytes per i-plane

    sub $1, %rsi                # rsi = n - 1 (loop bound for i, j, k)

    lea -1(%rsi), %r11          # r11 = 1 + ((n-2) & -4): end of vector part over k
    and $-4, %r11
    add $1, %r11

    vbroadcastsd .LC0(%rip), %ymm15   # ymm15 = 0.125 in all lanes

.Lhalf:                         # rdx = source, rcx = destination
    mov $1, %r8                 # i = 1
.Li_loop:
    lea 8(,%rsi,8), %r10        # r10 = 8*n  (rsi = n-1)
    mov %r8, %rax
    imul %r15, %rax
    add %rdx, %rax
    add %r10, %rax              # rax = &src(i,1,0): j loop starts at plane j = 1
    mov %r8, %r14
    imul %r15, %r14
    add %rcx, %r14
    add %r10, %r14              # r14 = &dst(i,1,0)
    mov $1, %r9                 # j = 1
.Lj_loop:                       # rax = &src(i,j,0), r14 = &dst(i,j,0)
    mov %rax, %rbx
    sub %r15, %rbx              # rbx = &src(i-1,j,0)
    mov %rax, %rbp
    add %r15, %rbp              # rbp = &src(i+1,j,0)
    lea 8(,%rsi,8), %r10        # r10 = 8*n
    mov %rax, %r12
    sub %r10, %r12              # r12 = &src(i,j-1,0)
    mov %rax, %r13
    add %r10, %r13              # r13 = &src(i,j+1,0)

    mov $1, %r10                # k = 1
.Lk_vec:
    cmp %r11, %r10
    jge .Lk_scalar
    vmovupd (%rax,%r10,8), %ymm0        # c = centre
    vaddpd %ymm0, %ymm0, %ymm5          # 2c
    vmovupd (%rbp,%r10,8), %ymm1
    vsubpd %ymm5, %ymm1, %ymm1
    vmovupd (%rbx,%r10,8), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1          # d_i
    vmovupd (%r13,%r10,8), %ymm2
    vsubpd %ymm5, %ymm2, %ymm2
    vmovupd (%r12,%r10,8), %ymm3
    vaddpd %ymm3, %ymm2, %ymm2          # d_j
    vmovupd 8(%rax,%r10,8), %ymm3
    vsubpd %ymm5, %ymm3, %ymm3
    vmovupd -8(%rax,%r10,8), %ymm4
    vaddpd %ymm4, %ymm3, %ymm3          # d_k
    vmulpd %ymm15, %ymm1, %ymm1         # 0.125 * d_i
    vmulpd %ymm15, %ymm2, %ymm2         # 0.125 * d_j
    vmulpd %ymm15, %ymm3, %ymm3         # 0.125 * d_k
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm1          # + c (added last)
    vmovupd %ymm1, (%r14,%r10,8)
    add $4, %r10
    jmp .Lk_vec
.Lk_scalar:
    cmp %rsi, %r10                # while k < n-1
    jge .Lj_next
.Lk_scalar_loop:
    vmovsd (%rax,%r10,8), %xmm0         # c
    vaddsd %xmm0, %xmm0, %xmm5          # 2c
    vmovsd (%rbp,%r10,8), %xmm1
    vsubsd %xmm5, %xmm1, %xmm1
    vmovsd (%rbx,%r10,8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1          # d_i
    vmovsd (%r13,%r10,8), %xmm2
    vsubsd %xmm5, %xmm2, %xmm2
    vmovsd (%r12,%r10,8), %xmm3
    vaddsd %xmm3, %xmm2, %xmm2          # d_j
    vmovsd 8(%rax,%r10,8), %xmm3
    vsubsd %xmm5, %xmm3, %xmm3
    vmovsd -8(%rax,%r10,8), %xmm4
    vaddsd %xmm4, %xmm3, %xmm3          # d_k
    vmulsd %xmm15, %xmm1, %xmm1
    vmulsd %xmm15, %xmm2, %xmm2
    vmulsd %xmm15, %xmm3, %xmm3
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm0, %xmm1, %xmm1          # + c (added last)
    vmovsd %xmm1, (%r14,%r10,8)
    add $1, %r10
    cmp %rsi, %r10
    jl .Lk_scalar_loop
.Lj_next:
    lea 8(,%rsi,8), %r10          # advance both line pointers by 8*n (to plane j+1)
    add %r10, %rax
    add %r10, %r14
    add $1, %r9                   # j++
    cmp %rsi, %r9
    jl .Lj_loop
    add $1, %r8                   # i++
    cmp %rsi, %r8
    jl .Li_loop

    xchg %rdx, %rcx               # swap source and destination
    sub $1, %rdi
    jnz .Lhalf

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0:
    .double 0.125

    .section .note.GNU-stack,"",@progbits
