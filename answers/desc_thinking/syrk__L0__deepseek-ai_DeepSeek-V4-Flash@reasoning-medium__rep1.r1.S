.text
.globl syrk
.type syrk, @function
syrk:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $40, %rsp

    movsd %xmm0, 0(%rsp)          # alpha
    movsd %xmm1, 8(%rsp)          # beta

    movq %rdi, %rbx               # n
    movq %rsi, %rbp               # m
    movq %rdx, %r14               # C
    movq %rcx, %r15               # A

    xorq %r8, %r8                 # i = 0

.Li_loop:
    cmpq %rbx, %r8
    jge .Ldone

    # r12 = &C[i][0]
    movq %r8, %rax
    imulq %rbx, %rax
    leaq (%r14,%rax,8), %r12

    # r13 = &A[i][0]
    movq %r8, %rax
    imulq %rbp, %rax
    leaq (%r15,%rax,8), %r13

    xorq %r9, %r9                 # j = 0

.Lj_loop:
    cmpq %r8, %r9
    jg .Lnext_i

    # r10 = &A[j][0]
    movq %r9, %rax
    imulq %rbp, %rax
    leaq (%r15,%rax,8), %r10

    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator
    vxorpd %xmm1, %xmm1, %xmm1   # scalar remainder accumulator

    xorq %r11, %r11               # k = 0
    movq %r13, %rsi
    movq %r10, %rdi

.Lk4_loop:
    movq %rbp, %rax
    subq %r11, %rax
    cmpq $4, %rax
    jl .Lk1_loop

    vmovupd (%rsi), %ymm2
    vmovupd (%rdi), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    addq $4, %r11
    addq $32, %rsi
    addq $32, %rdi
    jmp .Lk4_loop

.Lk1_loop:
    cmpq %rbp, %r11
    jge .Lk_done

    vmovsd (%rsi), %xmm2
    vmovsd (%rdi), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1

    incq %r11
    addq $8, %rsi
    addq $8, %rdi
    jmp .Lk1_loop

.Lk_done:
    # Reduce the 4-lane vector accumulator
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm0, %xmm1, %xmm0    # scalar dot product

    # alpha * dot
    vmovsd 0(%rsp), %xmm2
    vmulsd %xmm2, %xmm0, %xmm0

    # beta * C[i][j]
    vmovsd (%r12,%r9,8), %xmm1
    vmovsd 8(%rsp), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1

    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r12,%r9,8)

    incq %r9
    jmp .Lj_loop

.Lnext_i:
    incq %r8
    jmp .Li_loop

.Ldone:
    vzeroupper
    addq $40, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size syrk, .-syrk
