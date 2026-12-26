.globl jacobi2d
.section .rodata
.align 32
.LC0:
    .double 0.2
    .double 0.2
    .double 0.2
    .double 0.2

.text
.type jacobi2d, @function
jacobi2d:
    pushq %rbx
    pushq %r12
    pushq %rbp

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # Compute 2*tsteps (half-steps)
    leaq (%rdi,%rdi), %r13          # r13 = 2*tsteps

    # Load 0.2 into ymm15
    vbroadcastsd .LC0(%rip), %ymm15

    # vector length: vlen = 1 + ((n-2) & -4)
    movq %rsi, %rax
    subq $2, %rax
    andq $-4, %rax
    addq $1, %rax

.Lhalfstep_loop:
    testq %r13, %r13
    jz .Ldone

    # row counters: r8 = i (1..n-2)
    movq $1, %r8

    # row pointers for source row i=1
    leaq (%rdx,%rsi,8), %r10       # r10 = source row i (i=1)
    movq %rdx, %rbx                # rbx = source row i-1 (row 0)
    leaq (%rdx,%rsi,16), %r12      # r12 = source row i+1 (row 2)
    leaq (%rcx,%rsi,8), %r11       # r11 = dest row i (i=1)

.Lrow_loop:
    # check i < n-1
    leaq -1(%rsi), %rbp            # rbp = n-1
    cmpq %rbp, %r8
    jge .Lnext_halfstep

    # vector part: j=1..rax-1
    movq $1, %r9
.Lvec_loop:
    cmpq %rax, %r9
    jge .Lscalar_part

    # compute byte offset 8*j
    movq %r9, %rdi
    shlq $3, %rdi

    # centre
    movq %r10, %rax_tmp
    addq %rdi, %rax_tmp
    vmovupd (%rax_tmp), %ymm0
    # left
    vmovupd -8(%rax_tmp), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # right
    vmovupd 8(%rax_tmp), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # down
    movq %r12, %rax_tmp
    addq %rdi, %rax_tmp
    vmovupd (%rax_tmp), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    # up
    movq %rbx, %rax_tmp
    addq %rdi, %rax_tmp
    vmovupd (%rax_tmp), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    vmulpd %ymm15, %ymm0, %ymm0

    # store to dest
    movq %r11, %rax_tmp
    addq %rdi, %rax_tmp
    vmovupd %ymm0, (%rax_tmp)

    addq $4, %r9
    jmp .Lvec_loop

.Lscalar_part:
    cmpq %rsi, %r9
    jge .Lrow_end

    movq %r9, %rdi
    shlq $3, %rdi

    # centre
    movq %r10, %rax_tmp
    addq %rdi, %rax_tmp
    movsd (%rax_tmp), %xmm0
    # left
    movsd -8(%rax_tmp), %xmm1
    addsd %xmm1, %xmm0
    # right
    movsd 8(%rax_tmp), %xmm1
    addsd %xmm1, %xmm0
    # down
    movq %r12, %rax_tmp
    addq %rdi, %rax_tmp
    movsd (%rax_tmp), %xmm1
    addsd %xmm1, %xmm0
    # up
    movq %rbx, %rax_tmp
    addq %rdi, %rax_tmp
    movsd (%rax_tmp), %xmm1
    addsd %xmm1, %xmm0

    mulsd %xmm15, %xmm0

    # store scalar
    movq %r11, %rax_tmp
    addq %rdi, %rax_tmp
    movsd %xmm0, (%rax_tmp)

    incq %r9
    jmp .Lscalar_part

.Lrow_end:
    # advance pointers by 8*n bytes
    leaq (%r10,%rsi,8), %r10
    leaq (%rbx,%rsi,8), %rbx
    leaq (%r12,%rsi,8), %r12
    leaq (%r11,%rsi,8), %r11
    incq %r8
    jmp .Lrow_loop

.Lnext_halfstep:
    # swap source/dest
    movq %rdx, %rdi
    movq %rcx, %rdx
    movq %rdi, %rcx
    decq %r13
    jmp .Lhalfstep_loop

.Ldone:
    vzeroupper
    popq %rbp
    popq %r12
    popq %rbx
    ret

.size jacobi2d, .-jacobi2d
