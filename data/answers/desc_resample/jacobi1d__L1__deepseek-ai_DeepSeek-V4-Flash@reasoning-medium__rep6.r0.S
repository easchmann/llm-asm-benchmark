.globl jacobi1d
.type jacobi1d, @function

.section .rodata
.align 8
.one_third: .double 0.3333333333333333

.text
jacobi1d:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12        # tsteps
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A
    movq %rcx, %r15        # B

    # load 1/3 into all 4 lanes of ymm0
    leaq .one_third(%rip), %rax
    vbroadcastsd (%rax), %ymm0

    testq %r12, %r12
    jz  .done

.outer_loop:
    # ---- First pass: B[i] = (A[i-1]+A[i]+A[i+1])/3 ----
    movq $1, %rbx          # i = 1
    movq %r13, %rcx
    subq $5, %rcx          # n-5 (last i for vector group)
    cmpq $1, %rcx
    jl  .B_scalar

.B_vec_loop:
    cmpq %rcx, %rbx
    jg  .B_scalar

    # left: A[i-1 .. i+2]
    leaq -8(%r14,%rbx,8), %rsi
    vmovupd (%rsi), %ymm1
    # center: A[i .. i+3]
    leaq (%r14,%rbx,8), %rsi
    vmovupd (%rsi), %ymm2
    # right: A[i+1 .. i+4]
    leaq 8(%r14,%rbx,8), %rsi
    vmovupd (%rsi), %ymm3

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1

    leaq (%r15,%rbx,8), %rdi
    vmovupd %ymm1, (%rdi)

    addq $4, %rbx
    jmp .B_vec_loop

.B_scalar:
    movq %r13, %rcx
    subq $2, %rcx          # n-2 (last index to update)
    cmpq %rcx, %rbx
    jg  .B_done

.B_scalar_loop:
    leaq -8(%r14,%rbx,8), %rsi
    vmovsd (%rsi), %xmm1
    leaq (%r14,%rbx,8), %rsi
    vmovsd (%rsi), %xmm2
    leaq 8(%r14,%rbx,8), %rsi
    vmovsd (%rsi), %xmm3
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmovsd .one_third(%rip), %xmm4
    vmulsd %xmm4, %xmm1, %xmm1

    leaq (%r15,%rbx,8), %rdi
    vmovsd %xmm1, (%rdi)

    incq %rbx
    cmpq %rcx, %rbx
    jle .B_scalar_loop

.B_done:

    # ---- Second pass: A[i] = (B[i-1]+B[i]+B[i+1])/3 ----
    movq $1, %rbx          # i = 1
    movq %r13, %rcx
    subq $5, %rcx          # n-5
    cmpq $1, %rcx
    jl  .A_scalar

.A_vec_loop:
    cmpq %rcx, %rbx
    jg  .A_scalar

    # left: B[i-1 .. i+2]
    leaq -8(%r15,%rbx,8), %rsi
    vmovupd (%rsi), %ymm1
    # center: B[i .. i+3]
    leaq (%r15,%rbx,8), %rsi
    vmovupd (%rsi), %ymm2
    # right: B[i+1 .. i+4]
    leaq 8(%r15,%rbx,8), %rsi
    vmovupd (%rsi), %ymm3

    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1

    leaq (%r14,%rbx,8), %rdi
    vmovupd %ymm1, (%rdi)

    addq $4, %rbx
    jmp .A_vec_loop

.A_scalar:
    movq %r13, %rcx
    subq $2, %rcx          # n-2
    cmpq %rcx, %rbx
    jg  .A_done

.A_scalar_loop:
    leaq -8(%r15,%rbx,8), %rsi
    vmovsd (%rsi), %xmm1
    leaq (%r15,%rbx,8), %rsi
    vmovsd (%rsi), %xmm2
    leaq 8(%r15,%rbx,8), %rsi
    vmovsd (%rsi), %xmm3
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmovsd .one_third(%rip), %xmm4
    vmulsd %xmm4, %xmm1, %xmm1

    leaq (%r14,%rbx,8), %rdi
    vmovsd %xmm1, (%rdi)

    incq %rbx
    cmpq %rcx, %rbx
    jle .A_scalar_loop

.A_done:

    decq %r12
    jnz .outer_loop

.done:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .note.GNU-stack,"",@progbits
