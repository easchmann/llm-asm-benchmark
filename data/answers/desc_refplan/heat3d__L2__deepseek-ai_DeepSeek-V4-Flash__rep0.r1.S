    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = 2 * tsteps (half-steps)
    addq %rdi, %rdi

    # r15 = 8 * n * n  (bytes per i-plane)
    movq %rsi, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    movq %rax, %r15

    # Load 0.125 into ymm15
    movq $0x3FC0000000000000, %rax   # double 0.125
    vmovq %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15

    # r11 = 1 + ((n - 2) & -4)  = vector end index (multiple of 4)
    movq %rsi, %r11
    subq $2, %r11
    andq $-4, %r11
    incq %r11

    # rdx, rcx are source/dest pointers; first step A->B
    # We'll swap them each half-step.

.Lhalfstep_loop:
    # i = 1, loop while i < n-1
    movq $1, %r8
    cmpq %rsi, %r8
    jge .Lhalfstep_done

.Li_loop:
    # j = 1, loop while j < n-1
    movq $1, %r9
    cmpq %rsi, %r9
    jge .Li_loop_done

.Lj_loop:
    # compute offset = ((i*n + j)*n)*8
    movq %r8, %rax
    imulq %rsi, %rax
    addq %r9, %rax
    imulq %rsi, %rax
    shlq $3, %rax

    # rax = source + offset
    leaq (%rdx, %rax), %rax
    # r14 = dest + offset
    movq %rcx, %r14
    addq %rax, %r14

    # rbx = rax - r15 (line i-1)
    movq %rax, %rbx
    subq %r15, %rbx
    # rbp = rax + r15 (line i+1)
    movq %rax, %rbp
    addq %r15, %rbp
    # r12 = rax - 8*n (line j-1)
    movq %rax, %r12
    movq %rsi, %r13
    shlq $3, %r13
    subq %r13, %r12
    # r13 = rax + 8*n (line j+1)
    movq %rax, %r13
    movq %rsi, %rbp   # use rbp temporarily
    shlq $3, %rbp
    addq %rbp, %r13
    # restore rbp = rax + r15 (line i+1)
    movq %rax, %rbp
    addq %r15, %rbp

    # k = 1
    movq $1, %r10

    # vector loop while k < r11
    cmpq %r11, %r10
    jge .Lscalar_loop

.Lvector_loop:
    # c = rax + 8*k
    # load c
    vmovupd (%rax, %r10, 8), %ymm0   # center
    # load i+1
    vmovupd (%rbp, %r10, 8), %ymm1
    # load i-1
    vmovupd (%rbx, %r10, 8), %ymm2
    # compute d_i = ymm1 - 2*ymm0 + ymm2
    vsubpd %ymm0, %ymm1, %ymm1
    vsubpd %ymm0, %ymm1, %ymm1   # ymm1 = c+1 - 2c
    vaddpd %ymm2, %ymm1, %ymm1   # d_i

    # load j+1
    vmovupd (%r13, %r10, 8), %ymm2
    # load j-1
    vmovupd (%r12, %r10, 8), %ymm3
    # d_j = ymm2 - 2*ymm0 + ymm3
    vsubpd %ymm0, %ymm2, %ymm2
    vsubpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm3, %ymm2, %ymm2   # d_j

    # d_k: load k+1 and k-1
    vmovupd 8(%rax, %r10, 8), %ymm3   # k+1
    vmovupd -8(%rax, %r10, 8), %ymm4  # k-1
    vsubpd %ymm0, %ymm3, %ymm3
    vsubpd %ymm0, %ymm3, %ymm3
    vaddpd %ymm4, %ymm3, %ymm3   # d_k

    # total = (d_i + d_j) + d_k
    vaddpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1

    # result = c + 0.125 * total
    vmulpd %ymm15, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0

    # store to dest
    vmovupd %ymm0, (%r14, %r10, 8)

    # k += 4
    addq $4, %r10
    cmpq %r11, %r10
    jl .Lvector_loop

.Lscalar_loop:
    cmpq %rsi, %r10   # k < n-1 ?
    jge .Lj_loop_done

.Lscalar_iter:
    # scalar version, one element
    movsd (%rax, %r10, 8), %xmm0   # c
    movsd (%rbp, %r10, 8), %xmm1   # i+1
    movsd (%rbx, %r10, 8), %xmm2   # i-1
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm1
    addsd %xmm2, %xmm1   # d_i

    movsd (%r13, %r10, 8), %xmm2
    movsd (%r12, %r10, 8), %xmm3
    subsd %xmm0, %xmm2
    subsd %xmm0, %xmm2
    addsd %xmm3, %xmm2   # d_j

    movsd 8(%rax, %r10, 8), %xmm3
    movsd -8(%rax, %r10, 8), %xmm4
    subsd %xmm0, %xmm3
    subsd %xmm0, %xmm3
    addsd %xmm4, %xmm3   # d_k

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd %xmm15, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r14, %r10, 8)

    incq %r10
    cmpq %rsi, %r10
    jl .Lscalar_iter

.Lj_loop_done:
    incq %r9
    cmpq %rsi, %r9
    jl .Lj_loop

.Li_loop_done:
    incq %r8
    cmpq %rsi, %r8
    jl .Li_loop

.Lhalfstep_done:
    # swap rdx and rcx
    xchgq %rdx, %rcx
    decq %rdi
    jnz .Lhalfstep_loop

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size heat3d, .-heat3d
