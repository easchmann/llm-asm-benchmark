.section .text
.globl atax
atax:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx    # m
    movq %rsi, %rbp    # n
    movq %rdx, %r12    # A
    movq %rcx, %r13    # x
    movq %r8, %r14     # y
    movq %r9, %r15     # tmp

    # Zero y[0..n-1]
    xorps %xmm0, %xmm0
    testq %rbp, %rbp
    jz .Lzero_done
    movq %rbp, %rcx
    andq $-4, %rcx
    testq %rcx, %rcx
    jz .Lzero_scalar
    vxorps %ymm0, %ymm0, %ymm0
    xorl %edx, %edx
.Lzero_vec:
    vmovupd %ymm0, (%r14,%rdx,8)
    addq $4, %rdx
    cmpq %rcx, %rdx
    jne .Lzero_vec
.Lzero_scalar:
    cmpq %rcx, %rbp
    je .Lzero_done
    movq %rcx, %rdx
.Lzero_scalar_loop:
    vmovsd %xmm0, (%r14,%rdx,8)
    incq %rdx
    cmpq %rbp, %rdx
    jb .Lzero_scalar_loop
.Lzero_done:

    # i = 0
    xorl %r8d, %r8d
    jmp .Lrow_cond
.Lrow_loop:
    # row pointer r9 = A + i*n
    movq %r8, %rax
    imulq %rbp, %rax
    leaq (%r12,%rax,8), %r9

    # dot product: tmp[i] = sum_j A[i][j] * x[j]
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %ecx, %ecx          # j = 0
    movq %rbp, %rdx
    shrq $2, %rdx            # nvec = n/4
    testq %rdx, %rdx
    jz .Ldot_scalar
.Ldot_vec:
    vmovupd (%r9,%rcx,8), %ymm1
    vmovupd (%r13,%rcx,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $4, %rcx
    decq %rdx
    jnz .Ldot_vec

    # reduce ymm0 to scalar in xmm0[0]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

.Ldot_scalar:
    cmpq %rbp, %rcx
    jge .Ldot_done
    vmovsd (%r9,%rcx,8), %xmm1
    vmovsd (%r13,%rcx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %rcx
    jmp .Ldot_scalar
.Ldot_done:
    vmovsd %xmm0, (%r15,%r8,8)

    # Update y[j] += A[i][j] * tmp[i]
    vbroadcastsd %xmm0, %ymm3
    xorl %ecx, %ecx
    movq %rbp, %rdx
    shrq $2, %rdx
    testq %rdx, %rdx
    jz .Lupdate_scalar
.Lupdate_vec:
    vmovupd (%r14,%rcx,8), %ymm1
    vmovupd (%r9,%rcx,8), %ymm2
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rcx,8)
    addq $4, %rcx
    decq %rdx
    jnz .Lupdate_vec
.Lupdate_scalar:
    cmpq %rbp, %rcx
    jge .Lupdate_done
    vmovsd (%r14,%rcx,8), %xmm1
    vmovsd (%r9,%rcx,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r14,%rcx,8)
    incq %rcx
    jmp .Lupdate_scalar
.Lupdate_done:

    incq %r8
.Lrow_cond:
    cmpq %rbx, %r8
    jl .Lrow_loop

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
