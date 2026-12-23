.section .text
.globl syrk
.type syrk, @function

syrk:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = m
    movq %rdx, %r14          # r14 = C
    movq %rcx, %r15          # r15 = A

    vbroadcastsd %xmm0, %ymm2  # ymm2 = alpha
    vbroadcastsd %xmm1, %ymm3  # ymm3 = beta

    xorl %r8d, %r8d          # i = 0

.Li_loop:
    cmpq %r12, %r8
    jge .Ldone

    # r9 = A + i*m
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r9

    xorl %r10d, %r10d        # j = 0

.Lj_loop:
    # Stop when j > i (lower triangle only)
    cmpq %r10, %r8
    jl .Lnext_i

    # rbx = A + j*m
    movq %r10, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %rbx

    # rbp = &C[i*n + j]
    movq %r8, %rax
    imulq %r12, %rax
    addq %r10, %rax
    leaq (%r14,%rax,8), %rbp

    # Dot product: row_i . row_j
    vxorps %ymm4, %ymm4, %ymm4
    vxorpd %xmm7, %xmm7, %xmm7
    xorl %r11d, %r11d        # k = 0

    cmpq $4, %r13
    jl .Lno_vec

    movq %r13, %rdi
    subq $3, %rdi            # last possible vector start

.Lvec_loop:
    vmovupd (%r9,%r11,8), %ymm5
    vmovupd (%rbx,%r11,8), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    addq $4, %r11
    cmpq %rdi, %r11
    jl .Lvec_loop

.Lno_vec:
.Lrem_loop:
    cmpq %r13, %r11
    jge .Ldot_done

    vmovsd (%r9,%r11,8), %xmm5
    vmovsd (%rbx,%r11,8), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm7, %xmm7

    incq %r11
    jmp .Lrem_loop

.Ldot_done:
    # Horizontal sum of ymm4
    vextractf128 $1, %ymm4, %xmm5
    vaddpd %xmm5, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm5
    vaddsd %xmm5, %xmm4, %xmm4
    vaddsd %xmm7, %xmm4, %xmm4

    # C[i,j] = alpha*dot + beta*C[i,j]
    vmovsd (%rbp), %xmm6
    vmulsd %xmm3, %xmm6, %xmm6
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm6, %xmm4, %xmm4
    vmovsd %xmm4, (%rbp)

    incq %r10
    jmp .Lj_loop

.Lnext_i:
    incq %r8
    jmp .Li_loop

.Ldone:
    vzeroupper

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size syrk, .-syrk
.section .note.GNU-stack,"",@progbits
