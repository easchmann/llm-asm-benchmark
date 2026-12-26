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

    leaq (%rdi,%rdi), %rdi          # 2*tsteps half-steps
    vbroadcastsd .Lcst(%rip), %ymm15

    # r15 = 8*n*n (plane stride in bytes)
    movq %rsi, %r15
    imulq %rsi, %r15
    shlq $3, %r15
    # r13 = 8*n (row stride in bytes)
    movq %rsi, %r13
    shlq $3, %r13
    # vector end (1 + ((n-2) & -4))
    movq %rsi, %rax
    subq $2, %rax
    andq $-4, %rax
    addq $1, %rax
    movq %rax, %r11

.Lhalf:
    movq $1, %r8
.Li:
    cmpq %rsi, %r8
    jge .Ldone_half
    movq %r8, %rax
    imulq %rsi, %rax
    shlq $3, %rax
    movq %rax, %r9

    movq $1, %r10
.Lj:
    cmpq %rsi, %r10
    jge .Lnext_i
    leaq (%r9,%r10), %rax
    imulq %rsi, %rax
    shlq $3, %rax

    leaq (%rdx,%rax), %r12      # src line
    leaq (%rcx,%rax), %r14      # dst line

    # Set up six pointers
    movq %r12, %rbx
    subq %r15, %rbx             # i-1
    movq %r12, %rbp
    addq %r15, %rbp             # i+1
    movq %r12, %r9_tmp
    subq %r13, %r9_tmp          # j-1 (temporary)
    movq %r12, %r10_tmp
    addq %r13, %r10_tmp         # j+1 (temporary)
    # Need to use registers for j-1, j+1 that persist across k loop
    # Use r8 and r9 as temporaries since they're free now
    movq %r9_tmp, %r8
    movq %r10_tmp, %r9
    movq $1, %r10               # k

    # vector loop
    cmpq %r11, %r10
    jge .Lscalar_loop

.Lvec:
    vmovupd (%r12,%r10,8), %ymm0   # c
    vmovupd (%rbx,%r10,8), %ymm1   # i-1
    vmovupd (%rbp,%r10,8), %ymm2   # i+1
    vmovupd (%r8,%r10,8), %ymm3    # j-1
    vmovupd (%r9,%r10,8), %ymm4    # j+1
    vmovupd -8(%r12,%r10,8), %ymm5 # k-1
    vmovupd 8(%r12,%r10,8), %ymm6  # k+1

    # d_i = (i+1) - 2*c + (i-1)
    vsubpd %ymm2, %ymm0, %ymm7
    vsubpd %ymm0, %ymm7, %ymm7
    vaddpd %ymm1, %ymm7, %ymm7
    # d_j = (j+1) - 2*c + (j-1)
    vsubpd %ymm4, %ymm0, %ymm8
    vsubpd %ymm0, %ymm8, %ymm8
    vaddpd %ymm3, %ymm8, %ymm8
    # d_k = (k+1) - 2*c + (k-1)
    vsubpd %ymm6, %ymm0, %ymm9
    vsubpd %ymm0, %ymm9, %ymm9
    vaddpd %ymm5, %ymm9, %ymm9

    # result = ((0.125*d_i + 0.125*d_j) + 0.125*d_k) + c
    vmulpd %ymm15, %ymm7, %ymm7
    vmulpd %ymm15, %ymm8, %ymm8
    vmulpd %ymm15, %ymm9, %ymm9
    vaddpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm7, %ymm9, %ymm7
    vaddpd %ymm0, %ymm7, %ymm7

    vmovupd %ymm7, (%r14,%r10,8)

    addq $4, %r10
    cmpq %r11, %r10
    jl .Lvec

.Lscalar_loop:
    cmpq %rsi, %r10
    jge .Lnext_j

    movsd (%r12,%r10,8), %xmm0
    movsd (%rbx,%r10,8), %xmm1
    movsd (%rbp,%r10,8), %xmm2
    movsd (%r8,%r10,8), %xmm3
    movsd (%r9,%r10,8), %xmm4
    movsd -8(%r12,%r10,8), %xmm5
    movsd 8(%r12,%r10,8), %xmm6

    # compute same formula using vector ops on single scalars
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm2, %xmm8
    subsd %xmm7, %xmm8
    addsd %xmm1, %xmm8
    mulsd %xmm15, %xmm8

    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm4, %xmm9
    subsd %xmm7, %xmm9
    addsd %xmm3, %xmm9
    mulsd %xmm15, %xmm9

    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7
    movsd %xmm6, %xmm10
    subsd %xmm7, %xmm10
    addsd %xmm5, %xmm10
    mulsd %xmm15, %xmm10

    addsd %xmm8, %xmm9
    addsd %xmm9, %xmm10
    addsd %xmm0, %xmm10
    movsd %xmm10, (%r14,%r10,8)

    incq %r10
    jmp .Lscalar_loop

.Lnext_j:
    incq %r10
    movq %r10, %rax
    cmpq %rsi, %r10
    jl .Lj
    jmp .Lnext_i

.Lnext_i:
    incq %r8
    jmp .Li

.Ldone_half:
    xchgq %rdx, %rcx
    decq %rdi
    jnz .Lhalf

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .section .rodata
    .align 32
.Lcst:
    .double 0.125
    .fill 3,8,0
