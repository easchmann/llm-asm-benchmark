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

    # r15 = 8 * n * n (bytes per i-plane)
    movq %rsi, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    movq %rax, %r15

    # Load 0.125 into ymm15
    movq $0x3FC0000000000000, %rax
    vmovq %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15

    # r11 = 1 + ((n - 2) & -4) = vector end index
    movq %rsi, %r11
    subq $2, %r11
    andq $-4, %r11
    incq %r11

    # Save n for later
    movq %rsi, %r14          # r14 = n

.Lhalfstep_loop:
    # i = 1
    movq $1, %r8
    cmpq %r14, %r8
    jge .Lhalfstep_done

.Li_loop:
    # j = 1
    movq $1, %r9
    cmpq %r14, %r9
    jge .Li_loop_done

.Lj_loop:
    # offset = ((i*n + j)*n)*8
    movq %r8, %rax
    imulq %r14, %rax
    addq %r9, %rax
    imulq %r14, %rax
    shlq $3, %rax

    # source line pointer
    leaq (%rdx, %rax), %rax
    # destination line pointer
    movq %rcx, %r13
    addq %rax, %r13

    # rbx = source - r15 (i-1)
    movq %rax, %rbx
    subq %r15, %rbx
    # rbp = source + r15 (i+1)
    movq %rax, %rbp
    addq %r15, %rbp

    # r12 = source - 8*n (j-1)
    movq %r14, %r10
    shlq $3, %r10
    movq %rax, %r12
    subq %r10, %r12
    # r11? need to restore j+1 pointer temporarily
    # use r11 as temp? but r11 holds vector end
    # save 8*n in r11? we can use r11 later, but it's used in loop.
    # Let's compute 8*n into r11 for now, and restore later.
    # Actually we need 8*n for this and later will still need vector end.
    # Better: compute 8*n into a separate register, e.g., r12 is used.
    # Use r11 as temp now, will restore after.

    movq %r14, %r11
    shlq $3, %r11          # r11 = 8*n
    movq %rax, %r10
    addq %r11, %r10        # r10 = source + 8*n (j+1)
    # r10 now holds j+1 pointer
    # restore r11 = vector end
    movq %rsi, %r11
    subq $2, %r11
    andq $-4, %r11
    incq %r11

    # now r12 = j-1 pointer, r10 = j+1 pointer
    # k = 1
    movq $1, %rsi          # temporarily use rsi as k (will restore before loop)
    # wait, we need n later, but we have saved in r14.
    # Use rdi for k? but rdi is half-step counter.
    # Use r12? no, that's pointer.
    # Let's keep k in r13? but r13 is dest.
    # Use rsi since we have n in r14.
    movq $1, %rsi

    # vector loop
    cmpq %r11, %rsi
    jge .Lscalar_loop

.Lvector_loop:
    vmovupd (%rax, %rsi, 8), %ymm0
    vmovupd (%rbp, %rsi, 8), %ymm1
    vmovupd (%rbx, %rsi, 8), %ymm2
    vsubpd %ymm0, %ymm1, %ymm1
    vsubpd %ymm0, %ymm1, %ymm1
    vaddpd %ymm2, %ymm1, %ymm1

    vmovupd (%r10, %rsi, 8), %ymm2
    vmovupd (%r12, %rsi, 8), %ymm3
    vsubpd %ymm0, %ymm2, %ymm2
    vsubpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm3, %ymm2, %ymm2

    vmovupd 8(%rax, %rsi, 8), %ymm3
    vmovupd -8(%rax, %rsi, 8), %ymm4
    vsubpd %ymm0, %ymm3, %ymm3
    vsubpd %ymm0, %ymm3, %ymm3
    vaddpd %ymm4, %ymm3, %ymm3

    vaddpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm15, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%r13, %rsi, 8)

    addq $4, %rsi
    cmpq %r11, %rsi
    jl .Lvector_loop

.Lscalar_loop:
    cmpq %r14, %rsi
    jge .Lj_loop_done

.Lscalar_iter:
    movsd (%rax, %rsi, 8), %xmm0
    movsd (%rbp, %rsi, 8), %xmm1
    movsd (%rbx, %rsi, 8), %xmm2
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm1
    addsd %xmm2, %xmm1

    movsd (%r10, %rsi, 8), %xmm2
    movsd (%r12, %rsi, 8), %xmm3
    subsd %xmm0, %xmm2
    subsd %xmm0, %xmm2
    addsd %xmm3, %xmm2

    movsd 8(%rax, %rsi, 8), %xmm3
    movsd -8(%rax, %rsi, 8), %xmm4
    subsd %xmm0, %xmm3
    subsd %xmm0, %xmm3
    addsd %xmm4, %xmm3

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    mulsd %xmm15, %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r13, %rsi, 8)

    incq %rsi
    cmpq %r14, %rsi
    jl .Lscalar_iter

.Lj_loop_done:
    incq %r9
    cmpq %r14, %r9
    jl .Lj_loop

.Li_loop_done:
    incq %r8
    cmpq %r14, %r8
    jl .Li_loop

.Lhalfstep_done:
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
