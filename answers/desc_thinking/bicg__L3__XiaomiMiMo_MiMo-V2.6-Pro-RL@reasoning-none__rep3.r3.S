    .text
    .globl bicg
    .type bicg, @function
bicg:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq 40(%rsp), %r10

    movq %rcx, %rbx

    movq %rdi, %rcx
    movq %rbx, %r12

    vpxor %ymm15, %ymm15, %ymm15

.Ls_zero_loop_256:
    cmpq $4, %rcx
    jl .Ls_zero_tail
    vmovupd %ymm15, (%r12)
    addq $32, %r12
    subq $4, %rcx
    jmp .Ls_zero_loop_256

.Ls_zero_tail:
    cmpq $2, %rcx
    jl .Ls_zero_tail_1
    movq $0, (%r12)
    movq $0, 8(%r12)
    addq $16, %r12
    subq $2, %rcx
.Ls_zero_tail_1:
    cmpq $1, %rcx
    jl .Ls_zero_done
    movq $0, (%r12)

.Ls_zero_done:
    movq $0, %rax
.Lloop_i:
    movq %rax, %r12
    imulq %rdi, %r12
    leaq (%rdx, %r12, 8), %r12

    vxorpd %ymm0, %ymm0, %ymm0
    movq %rdi, %rcx
    movq %r9, %r13
    movq %r12, %r14

    cmpq $4, %rcx
    jl .Lq_tail
.Lq_loop_256:
    vmovupd (%r14), %ymm2
    vmovupd (%r13), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    addq $32, %r14
    addq $32, %r13
    subq $4, %rcx
    cmpq $4, %rcx
    jge .Lq_loop_256

.Lq_tail:
    testq %rcx, %rcx
    jle .Lq_redux
.Lq_tail_loop:
    vmovsd (%r14), %xmm2
    vmovsd (%r13), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    addq $8, %r14
    addq $8, %r13
    decq %rcx
    jg .Lq_tail_loop

.Lq_redux:
    vextractf128 $1, %ymm0, %xmm4
    vaddpd %xmm4, %xmm0, %xmm4
    vpermilps $0x4E, %xmm4, %xmm4
    vaddsd %xmm4, %xmm0, %xmm0

    vmovsd %xmm0, (%r8, %rax, 8)

    vmovsd (%r10, %rax, 8), %xmm1

    movq %r12, %r14
    movq %rbx, %r13
    movq %rdi, %rcx

    vmovddup %xmm1, %xmm5
    vinsertf128 $1, %xmm5, %ymm5, %ymm5

    cmpq $4, %rcx
    jl .Ls_tail
.Ls_loop_256:
    vmovupd (%r14), %ymm2
    vmulpd %ymm2, %ymm5, %ymm3
    vmovupd (%r13), %ymm4
    vaddpd %ymm4, %ymm3, %ymm6
    vmovupd %ymm6, (%r13)
    addq $32, %r14
    addq $32, %r13
    subq $4, %rcx
    cmpq $4, %rcx
    jge .Ls_loop_256

.Ls_tail:
    testq %rcx, %rcx
    jle .Ls_done
.Ls_tail_loop:
    vmovsd (%r14), %xmm2
    vmulsd %xmm2, %xmm1, %xmm3
    vmovsd (%r13), %xmm4
    vaddsd %xmm4, %xmm3, %xmm5
    vmovsd %xmm5, (%r13)
    addq $8, %r14
    addq $8, %r13
    decq %rcx
    jg .Ls_tail_loop

.Ls_done:
    incq %rax
    cmpq %rsi, %rax
    jl .Lloop_i

    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    retq
    .size bicg, .-bicg
