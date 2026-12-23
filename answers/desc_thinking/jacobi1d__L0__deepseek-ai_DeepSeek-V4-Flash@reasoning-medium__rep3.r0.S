    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move arguments to callee-saved registers
    movq %rdi, %rbx          # tsteps
    movq %rsi, %rbp          # n
    movq %rdx, %r12          # A
    movq %rcx, %r13          # B

    # Compute n - 2 (number of interior elements)
    leaq -2(%rbp), %r14      # r14 = n - 2

    # Load constant 1/3 into ymm4 (broadcast)
    vbroadcastsd .LC0(%rip), %ymm4

    # t = 0
    xorl %r8d, %r8d

.Louter_loop:
    cmpq %rbx, %r8
    jge .Lend_outer

    # ---- First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0 ----
    movq $1, %r9             # i = 1
    movq %rbp, %r15
    subq $4, %r15            # vector limit = n - 4

    cmpq %r15, %r9
    jge .Lfirst_scalar       # if i >= limit, skip vector loop

.Lfirst_vec_loop:
    # Addresses for three source vectors and destination
    leaq -8(%r12,%r9,8), %rax   # &A[i-1]
    leaq (%r12,%r9,8), %r10     # &A[i]
    leaq 8(%r12,%r9,8), %r11    # &A[i+1]
    leaq (%r13,%r9,8), %rcx     # &B[i]

    vmovupd (%rax), %ymm1
    vmovupd (%r10), %ymm2
    vmovupd (%r11), %ymm3
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx)

    addq $4, %r9
    cmpq %r15, %r9
    jl .Lfirst_vec_loop

.Lfirst_scalar:
    cmpq %r14, %r9
    jg .Lfirst_done          # if i > n-2, done

.Lfirst_scalar_loop:
    leaq -8(%r12,%r9,8), %rax
    leaq (%r12,%r9,8), %r10
    leaq 8(%r12,%r9,8), %r11
    leaq (%r13,%r9,8), %rcx

    vmovsd (%rax), %xmm0
    vmovsd (%r10), %xmm1
    vmovsd (%r11), %xmm2
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm4, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx)

    incq %r9
    cmpq %r14, %r9
    jle .Lfirst_scalar_loop

.Lfirst_done:

    # ---- Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0 ----
    movq $1, %r9
    movq %rbp, %r15
    subq $4, %r15

    cmpq %r15, %r9
    jge .Lsecond_scalar

.Lsecond_vec_loop:
    leaq -8(%r13,%r9,8), %rax   # &B[i-1]
    leaq (%r13,%r9,8), %r10     # &B[i]
    leaq 8(%r13,%r9,8), %r11    # &B[i+1]
    leaq (%r12,%r9,8), %rcx     # &A[i]

    vmovupd (%rax), %ymm1
    vmovupd (%r10), %ymm2
    vmovupd (%r11), %ymm3
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx)

    addq $4, %r9
    cmpq %r15, %r9
    jl .Lsecond_vec_loop

.Lsecond_scalar:
    cmpq %r14, %r9
    jg .Lsecond_done

.Lsecond_scalar_loop:
    leaq -8(%r13,%r9,8), %rax
    leaq (%r13,%r9,8), %r10
    leaq 8(%r13,%r9,8), %r11
    leaq (%r12,%r9,8), %rcx

    vmovsd (%rax), %xmm0
    vmovsd (%r10), %xmm1
    vmovsd (%r11), %xmm2
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm2, %xmm0, %xmm0
    vmulsd %xmm4, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx)

    incq %r9
    cmpq %r14, %r9
    jle .Lsecond_scalar_loop

.Lsecond_done:

    incq %r8
    jmp .Louter_loop

.Lend_outer:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.section .rodata
.align 8
.LC0:
    .double 0.3333333333333333333333333
