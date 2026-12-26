.section .rodata
.align 32
.LC0:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    pushq %rbx
    pushq %r12
    pushq %r13

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    shlq $1, %rdi                 # rdi = 2 * tsteps (half-steps)

    # rax = 1 + ((n-2) & -4)  (exclusive upper bound for vector loop)
    movq %rsi, %rax
    subq $2, %rax
    andq $-4, %rax
    addq $1, %rax

    # r13 = n - 1  (exclusive upper bound for scalar loop)
    movq %rsi, %r13
    decq %r13

    # ymm15 = broadcast 0.2
    vbroadcastsd .LC0(%rip), %ymm15

.Lhalf_step_loop:
    # Set up row pointers for first interior row (i=1)
    leaq (%rdx,%rsi,8), %r10     # source row 1
    movq %rdx, %rbx               # source row 0
    leaq (%r10,%rsi,8), %r12      # source row 2
    leaq (%rcx,%rsi,8), %r11      # dest row 1

    movq $1, %r8                  # row index i = 1

.Lrow_loop:
    movq $1, %r9                  # column index j = 1

.Lvector_loop:
    cmpq %rax, %r9
    jge .Lscalar_loop

    # Vector body: process 4 doubles (j, j+1, j+2, j+3)
    vmovupd (%r10,%r9,8), %ymm0           # center
    vmovupd -8(%r10,%r9,8), %ymm1         # left
    vaddpd %ymm0, %ymm1, %ymm0            # center + left
    vmovupd 8(%r10,%r9,8), %ymm1          # right
    vaddpd %ymm0, %ymm1, %ymm0            # + right
    vmovupd (%r12,%r9,8), %ymm1           # down
    vaddpd %ymm0, %ymm1, %ymm0            # + down
    vmovupd (%rbx,%r9,8), %ymm1           # up
    vaddpd %ymm0, %ymm1, %ymm0            # + up
    vmulpd %ymm0, %ymm15, %ymm0           # *0.2
    vmovupd %ymm0, (%r11,%r9,8)           # store

    addq $4, %r9
    jmp .Lvector_loop

.Lscalar_loop:
    cmpq %r13, %r9
    jge .Lrow_advance

    # Scalar body: process one double
    vmovsd (%r10,%r9,8), %xmm0            # center
    vmovsd -8(%r10,%r9,8), %xmm1          # left
    vaddsd %xmm0, %xmm1, %xmm0            # center + left
    vmovsd 8(%r10,%r9,8), %xmm1           # right
    vaddsd %xmm0, %xmm1, %xmm0            # + right
    vmovsd (%r12,%r9,8), %xmm1            # down
    vaddsd %xmm0, %xmm1, %xmm0            # + down
    vmovsd (%rbx,%r9,8), %xmm1            # up
    vaddsd %xmm0, %xmm1, %xmm0            # + up
    vmulsd %xmm0, %xmm15, %xmm0           # *0.2 (xmm15 = low 64 bits of ymm15)
    vmovsd %xmm0, (%r11,%r9,8)

    incq %r9
    jmp .Lscalar_loop

.Lrow_advance:
    # Advance all four row pointers by n*8 bytes
    leaq (%r10,%rsi,8), %r10
    leaq (%rbx,%rsi,8), %rbx
    leaq (%r12,%rsi,8), %r12
    leaq (%r11,%rsi,8), %r11

    incq %r8
    cmpq %r13, %r8
    jl .Lrow_loop

    # Swap source and destination matrices
    xchgq %rdx, %rcx

    decq %rdi
    jnz .Lhalf_step_loop

    popq %r13
    popq %r12
    popq %rbx
    vzeroupper
    ret

.size jacobi2d, .-jacobi2d
