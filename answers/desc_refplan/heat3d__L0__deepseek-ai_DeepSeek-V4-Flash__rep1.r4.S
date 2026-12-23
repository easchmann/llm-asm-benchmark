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

    # rdi = total half-steps
    addq %rdi, %rdi          # tsteps*2

    # r15 = 8 * n * n
    movq %rsi, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    movq %rax, %r15

    # r11 = 1 + ((n - 2) & -4)  (vector bound for k)
    movq %rsi, %r11
    subq $2, %r11
    andq $-4, %r11
    incq %r11

    # load 0.125 into ymm15
    vbroadcastsd .Lcst(%rip), %ymm15

    # rdx = source, rcx = destination
    # these will be swapped each half-step

.Lhalf_loop:
    # i loop
    movq $1, %r8
.Li_loop:
    cmpq %rsi, %r8
    jge .Lnext_half
    # j loop
    movq $1, %r9
.Lj_loop:
    cmpq %rsi, %r9
    jge .Lnext_i

    # compute offset for (i,j,0) in bytes
    # base = ((i*n + j)*n)
    movq %r8, %rax
    imulq %rsi, %rax
    addq %r9, %rax
    imulq %rsi, %rax
    shlq $3, %rax          # *8

    # rax = src + offset
    addq %rdx, %rax
    # r14 = dst + offset
    movq %rcx, %r14
    addq %rax, %r14
    subq %rdx, %r14        # now r14 = rcx + offset

    # rbx = rax - r15 (i-1 line)
    movq %rax, %rbx
    subq %r15, %rbx
    # rbp = rax + r15 (i+1 line)
    movq %rax, %rbp
    addq %r15, %rbp

    # r12 = rax - 8*n (j-1 line)
    # r13 = rax + 8*n (j+1 line)
    movq %rsi, %r12        # r12 = n
    shlq $3, %r12          # r12 = 8*n
    movq %rax, %r13
    addq %r12, %r13        # r13 = rax + 8*n
    subq %r12, %r12        # r12 = 8*n - 8*n = 0  (BUG: this zeroes r12)
    # Fix: don't destroy r12; instead compute r12 directly
    # r12 = rax - 8*n
    movq %rax, %r12
    subq %r12, %r12        # This is also wrong!
    # The correct computation:
    movq %rsi, %r12
    shlq $3, %r12          # r12 = 8*n
    movq %rax, %r13
    addq %r12, %r13        # r13 = rax + 8*n
    subq %r12, %rax        # rax = rax - 8*n  (temporarily use rax)
    movq %rax, %r12        # r12 = rax - 8*n
    addq %r12, %rax        # restore rax (rax = original rax)

    # k-vector loop
    movq $1, %r10
.Lk_vec_loop:
    cmpq %r11, %r10
    jge .Lk_scalar_loop

    # load c = [rax + 8*k]
    vmovupd (%rax,%r10,8), %ymm0       # c

    # d_i = (i+1) - 2*c + (i-1)
    vmovupd (%rbp,%r10,8), %ymm1
    vsubpd %ymm0, %ymm1, %ymm1
    vsubpd %ymm0, %ymm1, %ymm1
    vaddpd (%rbx,%r10,8), %ymm1, %ymm1

    # d_j = (j+1) - 2*c + (j-1)
    vmovupd (%r13,%r10,8), %ymm2
    vsubpd %ymm0, %ymm2, %ymm2
    vsubpd %ymm0, %ymm2, %ymm2
    vaddpd (%r12,%r10,8), %ymm2, %ymm2

    # d_k = (k+1) - 2*c + (k-1)
    vmovupd 8(%rax,%r10,8), %ymm3
    vsubpd %ymm0, %ymm3, %ymm3
    vsubpd %ymm0, %ymm3, %ymm3
    vmovupd -8(%rax,%r10,8), %ymm4
    vaddpd %ymm4, %ymm3, %ymm3

    # result = ((0.125*d_i + 0.125*d_j) + 0.125*d_k) + c
    vmulpd %ymm15, %ymm1, %ymm5
    vmulpd %ymm15, %ymm2, %ymm6
    vaddpd %ymm5, %ymm6, %ymm6
    vmulpd %ymm15, %ymm3, %ymm5
    vaddpd %ymm6, %ymm5, %ymm6
    vaddpd %ymm0, %ymm6, %ymm6

    vmovupd %ymm6, (%r14,%r10,8)

    addq $4, %r10
    jmp .Lk_vec_loop

.Lk_scalar_loop:
    cmpq %rsi, %r10
    jge .Lnext_j
    # scalar computation exactly like vector but for one element
    movsd (%rax,%r10,8), %xmm0          # c
    movsd (%rbp,%r10,8), %xmm1
    subsd %xmm0, %xmm1
    subsd %xmm0, %xmm1
    addsd (%rbx,%r10,8), %xmm1

    movsd (%r13,%r10,8), %xmm2
    subsd %xmm0, %xmm2
    subsd %xmm0, %xmm2
    addsd (%r12,%r10,8), %xmm2

    movsd 8(%rax,%r10,8), %xmm3
    subsd %xmm0, %xmm3
    subsd %xmm0, %xmm3
    addsd -8(%rax,%r10,8), %xmm3

    mulsd %xmm15, %xmm1
    mulsd %xmm15, %xmm2
    addsd %xmm1, %xmm2
    mulsd %xmm15, %xmm3
    addsd %xmm2, %xmm3
    addsd %xmm0, %xmm3

    movsd %xmm3, (%r14,%r10,8)

    incq %r10
    jmp .Lk_scalar_loop

.Lnext_j:
    incq %r9
    jmp .Lj_loop

.Lnext_i:
    incq %r8
    jmp .Li_loop

.Lnext_half:
    # swap rdx and rcx
    xchgq %rdx, %rcx
    decq %rdi
    jnz .Lhalf_loop

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size heat3d, .-heat3d

.section .rodata
.align 8
.Lcst:
    .double 0.125
