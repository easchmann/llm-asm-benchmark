.text
.globl spmv
.type spmv, @function

spmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack layout after 5 pushes (40 bytes):
    # rsp+0:  r15, rsp+8: r14, rsp+16: r13, rsp+24: r12, rsp+32: rbx
    # rsp+40: return address
    # rsp+48: y (7th argument, on stack)

    movq 48(%rsp), %r14    # r14 = &y[0]

    xorl %r10d, %r10d      # r10 = row index i

.Lrow:
    cmpq %rdi, %r10
    jge .Ldone

    movq (%rdx, %r10, 8), %rax       # rax = start = rowptr[i]
    movq 8(%rdx, %r10, 8), %r13
    subq %rax, %r13                  # r13 = length = rowptr[i+1] - rowptr[i]

    vxorpd %xmm0, %xmm0, %xmm0      # sum = 0.0

    testq %r13, %r13                 # if length <= 0, store 0
    jle .Lstore

    cmpq $4, %r13
    jl .Lscalar

    # ---- Vector kernel: process 4 elements per iteration ----
    movq %r13, %r15
    shrq $2, %r15                   # r15 = number of 4-element chunks
    andq $3, %r13                   # r13 = remainder count

    vxorpd %ymm3, %ymm3, %ymm3     # accumulator for vector part

.Lvec:
    # Load 4 column indices
    movq (%rcx, %rax, 8), %rbx
    movq 8(%rcx, %rax, 8), %r11
    movq 16(%rcx, %rax, 8), %r12
    movq 24(%rcx, %rax, 8), %rsi   # ncols in %rsi is unused, safe to clobber

    # Gather x[col[k]] values
    vmovsd (%r9, %rbx, 8), %xmm1
    vmovsd (%r9, %r11, 8), %xmm2
    vmovsd (%r9, %r12, 8), %xmm4
    vmovsd (%r9, %rsi, 8), %xmm5

    # Pack into ymm1 = [x0, x1, x2, x3]
    vunpcklpd %xmm2, %xmm1, %xmm1  # xmm1 = [x0, x1]
    vunpcklpd %xmm5, %xmm4, %xmm4  # xmm4 = [x2, x3]
    vinsertf128 $1, %xmm4, %ymm1, %ymm1

    # Load 4 val[k] values
    vmovupd (%r8, %rax, 8), %xmm2       # [v0, v1]
    vmovupd 16(%r8, %rax, 8), %xmm4     # [v2, v3]
    vinsertf128 $1, %xmm4, %ymm2, %ymm2 # [v0, v1, v2, v3]

    # ymm2 = ymm2 * ymm1; ymm3 += ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3

    addq $4, %rax
    decq %r15
    jnz .Lvec

    # Horizontal reduction: ymm3 -> xmm0 (xmm0 was 0)
    vextractf128 $1, %ymm3, %xmm1  # xmm1 = [s2, s3]
    vaddpd %xmm3, %xmm1, %xmm0     # xmm0 = [s0+s2, s1+s3]
    vunpckhpd %xmm0, %xmm0, %xmm1  # xmm1 = [s1+s3, ?]
    vaddsd %xmm1, %xmm0, %xmm0     # xmm0[0] = s0+s2+s1+s3

    vzeroupper

    # ---- Scalar remainder (r13 elements) ----
    testq %r13, %r13
    jle .Lstore

.Lrem:
    movq (%rcx, %rax, 8), %rbx
    movsd (%r8, %rax, 8), %xmm1
    mulsd (%r9, %rbx, 8), %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    decq %r13
    jnz .Lrem
    jmp .Lstore

    # ---- Scalar loop for rows with 1-3 elements ----
.Lscalar:
.Lscalar_body:
    movq (%rcx, %rax, 8), %rbx
    movsd (%r8, %rax, 8), %xmm1
    mulsd (%r9, %rbx, 8), %xmm1
    addsd %xmm1, %xmm0
    incq %rax
    decq %r13
    jnz .Lscalar_body

.Lstore:
    movsd %xmm0, (%r14, %r10, 8)   # y[i] = sum
    incq %r10
    jmp .Lrow

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    xorl %eax, %eax
    ret
.size spmv, .-spmv
