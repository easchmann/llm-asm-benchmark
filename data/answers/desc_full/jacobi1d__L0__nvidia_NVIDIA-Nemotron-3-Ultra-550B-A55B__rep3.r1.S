.section .rodata
.align 32
one_third:
    .double 0.33333333333333331483

.section .text
.globl jacobi1d
.type jacobi1d, @function
.align 16
jacobi1d:
    vbroadcastsd one_third(%rip), %ymm6   # load 1/3 into ymm6

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    testq %rdi, %rdi
    jle .Lreturn

.Louter_loop:
    # Loop 1: B from A
    movq %rsi, %rax
    subq $2, %rax
    shrq $2, %rax           # vector loop count (process 4 doubles per iteration)
    jz .Lvec_done1

    leaq (%rdx), %r8        # A[0]
    leaq 8(%rdx), %r9       # A[1]
    leaq 16(%rdx), %r10     # A[2]
    leaq 8(%rcx), %r11      # B[1]

.Lvec_loop1:
    vmovupd (%r8), %ymm0
    vmovupd (%r9), %ymm1
    vmovupd (%r10), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)
    addq $32, %r8
    addq $32, %r9
    addq $32, %r10
    addq $32, %r11
    decq %rax
    jnz .Lvec_loop1

.Lvec_done1:
    # Scalar remainder for Loop 1
    movq %rsi, %rax
    subq $2, %rax
    andq $3, %rax
    jz .Lloop1_done

.Lscalar1:
    vmovsd (%r8), %xmm0
    vaddsd (%r9), %xmm0, %xmm0
    vaddsd (%r10), %xmm0, %xmm0
    vmulsd %xmm6, %xmm0, %xmm0
    vmovsd %xmm0, (%r11)
    addq $8, %r8
    addq $8, %r9
    addq $8, %r10
    addq $8, %r11
    decq %rax
    jnz .Lscalar1

.Lloop1_done:

    # Loop 2: A from B
    movq %rsi, %rax
    subq $2, %rax
    shrq $2, %rax
    jz .Lvec_done2

    leaq (%rcx), %r8        # B[0]
    leaq 8(%rcx), %r9       # B[1]
    leaq 16(%rcx), %r10     # B[2]
    leaq 8(%rdx), %r11      # A[1]

.Lvec_loop2:
    vmovupd (%r8), %ymm0
    vmovupd (%r9), %ymm1
    vmovupd (%r10), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%r11)
    addq $32, %r8
    addq $32, %r9
    addq $32, %r10
    addq $32, %r11
    decq %rax
    jnz .Lvec_loop2

.Lvec_done2:
    movq %rsi, %rax
    subq $2, %rax
    andq $3, %rax
    jz .Lloop2_done

.Lscalar2:
    vmovsd (%r8), %xmm0
    vaddsd (%r9), %xmm0, %xmm0
    vaddsd (%r10), %xmm0, %xmm0
    vmulsd %xmm6, %xmm0, %xmm0
    vmovsd %xmm0, (%r11)
    addq $8, %r8
    addq $8, %r9
    addq $8, %r10
    addq $8, %r11
    decq %rax
    jnz .Lscalar2

.Lloop2_done:

    decq %rdi
    jnz .Louter_loop

.Lreturn:
    ret

.size jacobi1d, .-jacobi1d
