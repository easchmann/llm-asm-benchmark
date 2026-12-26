    .globl jacobi1d
    .type jacobi1d, @function
    .text

    .section .rodata
.Lone_third:
    .quad 0x3FD5555555555555
    .section .text

jacobi1d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B

    # rbx = (n-2) / 4, r12 = (n-2) % 4
    mov %rsi, %rbx
    sub $2, %rbx
    mov %rbx, %r12
    shr $2, %rbx
    and $3, %r12

    # ymm0 = 1/3 broadcast to all lanes
    vmovsd .Lone_third(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

.Louter:
    # Phase 1: B[1..n-2] = (A[i-1] + A[i] + A[i+1]) / 3
    mov %rdx, %r13            # src base = A
    leaq 8(%rcx), %r14        # dst base = B + 8
    mov %rbx, %r15            # vector iteration count

.Lvec_ba:
    test %r15, %r15
    jz .Lscalar_ba
    vmovupd (%r13), %ymm1      # A[i-1 .. i+2]
    vmovupd 8(%r13), %ymm2     # A[i   .. i+3]
    vmovupd 16(%r13), %ymm3    # A[i+1 .. i+4]
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14)
    addq $32, %r13
    addq $32, %r14
    decq %r15
    jmp .Lvec_ba

.Lscalar_ba:
    mov %r12, %r15
    test %r15, %r15
    jz .Lphase2
.Lscalar_ba_loop:
    vmovsd (%r13), %xmm1
    vmovsd 8(%r13), %xmm2
    vmovsd 16(%r13), %xmm3
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd .Lone_third(%rip), %xmm1, %xmm1
    vmovsd %xmm1, (%r14)
    addq $8, %r13
    addq $8, %r14
    decq %r15
    jnz .Lscalar_ba_loop

.Lphase2:
    # Phase 2: A[1..n-2] = (B[i-1] + B[i] + B[i+1]) / 3
    mov %rcx, %r13            # src base = B
    leaq 8(%rdx), %r14        # dst base = A + 8
    mov %rbx, %r15            # vector iteration count

.Lvec_ab:
    test %r15, %r15
    jz .Lscalar_ab
    vmovupd (%r13), %ymm1
    vmovupd 8(%r13), %ymm2
    vmovupd 16(%r13), %ymm3
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14)
    addq $32, %r13
    addq $32, %r14
    decq %r15
    jmp .Lvec_ab

.Lscalar_ab:
    mov %r12, %r15
    test %r15, %r15
    jz .Lend_outer
.Lscalar_ab_loop:
    vmovsd (%r13), %xmm1
    vmovsd 8(%r13), %xmm2
    vmovsd 16(%r13), %xmm3
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1
    vmulsd .Lone_third(%rip), %xmm1, %xmm1
    vmovsd %xmm1, (%r14)
    addq $8, %r13
    addq $8, %r14
    decq %r15
    jnz .Lscalar_ab_loop

.Lend_outer:
    decq %rdi
    jnz .Louter

    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
    .size jacobi1d, . - jacobi1d
