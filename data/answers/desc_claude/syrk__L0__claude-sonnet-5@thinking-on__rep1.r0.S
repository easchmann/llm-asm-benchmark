.text
.globl syrk
.type syrk,@function
syrk:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rdi, %r8      # n
    movq %rsi, %r9      # m
    movq %rdx, %r10     # C
    movq %rcx, %r11     # A

    vbroadcastsd %xmm0, %ymm14   # alpha broadcast (xmm14 low lane = alpha)
    vbroadcastsd %xmm1, %ymm15   # beta broadcast  (xmm15 low lane = beta)

    xorq %rax, %rax             # i = 0
.Li_loop:
    cmpq %r8, %rax
    jge .Lend

    movq %rax, %r12
    imulq %r9, %r12
    leaq (%r11, %r12, 8), %r12   # r12 = rowAi = A + i*m

    movq %rax, %r13
    imulq %r8, %r13
    leaq (%r10, %r13, 8), %r13   # r13 = &C[i*n]

    # scale C[i*n + 0 .. i] by beta  (i+1 elements)
    movq %rax, %rcx
    incq %rcx                    # rcx = i+1
    movq %r13, %rdx
    movq %rcx, %rsi
.Lscale_vec:
    cmpq $4, %rsi
    jl .Lscale_tail
    vmovupd (%rdx), %ymm0
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx)
    addq $32, %rdx
    subq $4, %rsi
    jmp .Lscale_vec
.Lscale_tail:
    cmpq $0, %rsi
    je .Lscale_done
    vmovsd (%rdx), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx)
    addq $8, %rdx
    decq %rsi
    jmp .Lscale_tail
.Lscale_done:

    xorq %rbx, %rbx              # j = 0
.Lj_loop:
    cmpq %rax, %rbx
    jg .Lj_done

    movq %rbx, %r14
    imulq %r9, %r14
    leaq (%r11, %r14, 8), %r14   # r14 = rowAj = A + j*m

    vxorpd %ymm2, %ymm2, %ymm2
    movq %r9, %rcx               # remaining = m
    movq %r12, %rdx               # p1 = rowAi
    movq %r14, %rsi               # p2 = rowAj
.Ldot_vec:
    cmpq $4, %rcx
    jl .Ldot_tail
    vmovupd (%rdx), %ymm0
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    addq $32, %rdx
    addq $32, %rsi
    subq $4, %rcx
    jmp .Ldot_vec
.Ldot_tail:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
.Ldot_tail_loop:
    cmpq $0, %rcx
    je .Ldot_done
    vmovsd (%rdx), %xmm0
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm2, %xmm2
    addq $8, %rdx
    addq $8, %rsi
    decq %rcx
    jmp .Ldot_tail_loop
.Ldot_done:
    vmulsd %xmm14, %xmm2, %xmm2

    movq %r13, %rdx
    leaq (%rdx, %rbx, 8), %rdx
    vmovsd (%rdx), %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx)

    incq %rbx
    jmp .Lj_loop
.Lj_done:

    incq %rax
    jmp .Li_loop
.Lend:

    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size syrk, .-syrk
