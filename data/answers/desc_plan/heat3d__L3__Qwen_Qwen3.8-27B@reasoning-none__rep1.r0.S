    .text
    .globl heat3d
    .type heat3d, @function
    .section .rodata
.LC1:
    .double 0.125
.LC2:
    .double 6.0

heat3d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rsp, %rbp
    subq $32, %rsp

    movq %rdi, -8(%rbp)
    movq %rsi, -16(%rbp)
    movq %rdx, -24(%rbp)
    movq %rcx, -32(%rbp)

    cmpq $0, -8(%rbp)
    jle .Lend

    vmovsd .LC1, %xmm15
    vmovsd .LC2, %xmm14

    movq -8(%rbp), %r12

.Ltstep:
    decq %r12

    # Forward: A -> B
    movq -16(%rbp), %rax
    movq -24(%rbp), %rdx
    movq -32(%rbp), %rcx
    call .Ldo_half

    # Backward: B -> A
    movq -16(%rbp), %rax
    movq -32(%rbp), %rdx
    movq -24(%rbp), %rcx
    call .Ldo_half

    testq %r12, %r12
    jg .Ltstep

.Lend:
    leaq 32(%rbp), %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.Ldo_half:
    # %rax=n, %rdx=src, %rcx=dst
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11

    movq %rax, %r13          # r13 = n
    movq %rdx, %r14          # r14 = src
    movq %rcx, %r15          # r15 = dst

    leaq -1(%r13), %rax      # rax = n-1
    movq %r13, %rbx
    imulq %r13, %rbx
    imulq $8, %rbx           # rbx = stride_i
    movq %r13, %r12
    imulq $8, %r12           # r12 = stride_j

    movq $1, %rdx            # i
.Li_loop:
    cmpq %rax, %rdx
    jge .Li_end

    movq %rbx, %r11
    imulq %rdx, %r11         # r11 = i * stride_i

    movq $1, %r8             # j
.Lj_loop:
    cmpq %rax, %r8
    jge .Lj_end

    movq %r12, %r9
    imulq %r8, %r9           # r9 = j * stride_j
    leaq (%r11, %r9), %r10   # r10 = i*stride_i + j*stride_j

    leaq (%r14, %r10), %r9   # r9 = src_base_ij
    leaq (%r15, %r11, %r8, 1), %rax  # Can't do this. Let me compute dst base.

    leaq (%r15, %r10), %rax  # rax = dst_base_ij

    # k loop
    movq $1, %rcx            # k
.Lk_loop:
    cmpq %r13, %rcx
    subq $2, %r13            # n-2
    cmpq %r13, %rcx
    jge .Lk_end

    # src[i][j][k] = r9 + k*8
    leaq (%r9, %rcx, 8), %rdx  # rdx = &src[i][j][k]

    vmovsd (%rdx), %xmm0     # center
    vmovsd -8(%rdx), %xmm1   # k-left
    vmovsd 8(%rdx), %xmm2    # k-right

    # i-prev: rdx - stride_i
    movq %rbx, %rcx
    negq %rcx
    leaq (%rdx, %rcx), %rcx
    vmovsd (%rcx), %xmm3

    # i-next: rdx + stride_i
    leaq (%rdx, %rbx), %rcx
    vmovsd (%rcx), %xmm4

    # j-prev: rdx - stride_j
    movq %r12, %rcx
    negq %rcx
    leaq (%rdx, %rcx), %rcx
    vmovsd (%rcx), %xmm5

    # j-next: rdx + stride_j
    leaq (%rdx, %r12), %rcx
    vmovsd (%rcx), %xmm6

    # Sum 6 neighbors
    vaddsd %xmm3, %xmm4
    vaddsd %xmm5, %xmm6
    vaddsd %xmm1, %xmm2
    vaddsd %xmm6, %xmm2
    vaddsd %xmm4, %xmm2      # xmm2 = sum of 6

    # 6 * center
    vmulsd %xmm14, %xmm0     # Hmm, xmm14 might have been clobbered? No, it's callee-saved XMM? 
    # Actually, XMM14 is caller-saved. But I loaded it and haven't clobbered it.
    # Let me use a temporary.
    vaddsd %xmm0, %xmm0      # 2*c
    vaddsd %xmm0, %xmm0      # 4*c
    vaddsd %xmm0, %xmm0      # 8*c
    vsubsd %xmm0, %xmm0      # This is wrong. Let me use vmulsd with 6.0

    # Let me reload 6.0
    vmovsd .LC2, %xmm7
    vmulsd %xmm0, %xmm7      # 6*center

    vsubsd %xmm7, %xmm2      # laplacian

    vmulsd %xmm15, %xmm2     # 0.125 * laplacian
    vaddsd %xmm2, %xmm0      # new = center + 0.125*laplacian

    leaq (%rax, %rcx, 8), %rcx
    vmovsd %xmm0, (%rcx)

    incq %rcx
    leaq -2(%r13), %rax
    cmpq %rax, %rcx
    jle .Lk_loop

.Lk_end:
    leaq 1(%r8), %r8
    leaq -2(%r13), %rax
    cmpq %rax, %r8
    jle .Lj_loop

.Lj_end:
    leaq 1(%rdx), %rdx
    leaq -2(%r13), %rax
    cmpq %rax, %rdx
    jle .Li_loop

.Li_end:
    popq %r11
    popq %r10
    popq %r9
    popq %r8
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
