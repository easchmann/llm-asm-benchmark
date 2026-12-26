    .arch avx2
    .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    pushq %r12
    pushq %r13
    pushq %r14

    # rdi=tsteps, rsi=n, rdx=A, rcx=B
    lea -2(%rsi), %r14     # r14 = n-2
    mov %r14, %r10
    shr $2, %r10           # r10 = vector_count = (n-2)/4

    vbroadcastsd .Lc(%rip), %ymm0

.Ltloop:
    # B update
    mov %rdx, %r12         # r12 = A
    lea 8(%rcx), %r13      # r13 = B+1
    mov %r10, %r9
    test %r9, %r9
    jz .Lb_tail
.Lb_vec:
    vmovupd (%r12), %ymm1
    vmovupd 8(%r12), %ymm2
    vmovupd 16(%r12), %ymm3
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r13)
    add $32, %r12
    add $32, %r13
    dec %r9
    jnz .Lb_vec
.Lb_tail:
    mov %r10, %r8
    shl $2, %r8
    add $1, %r8            # i = 1 + 4*vector_count
.Lb_tail_loop:
    cmp %r14, %r8
    jg .Lb_tail_end
    lea -8(%rdx, %r8, 8), %rax
    vmovsd (%rax), %xmm1
    vmovsd (%rdx, %r8, 8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    lea 8(%rdx, %r8, 8), %rax
    vmovsd (%rax), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmulsd .Lc_scalar(%rip), %xmm1, %xmm1
    vmovsd %xmm1, (%rcx, %r8, 8)
    inc %r8
    jmp .Lb_tail_loop
.Lb_tail_end:

    # A update
    mov %rcx, %r12         # r12 = B
    lea 8(%rdx), %r13      # r13 = A+1
    mov %r10, %r9
    test %r9, %r9
    jz .La_tail
.La_vec:
    vmovupd (%r12), %ymm1
    vmovupd 8(%r12), %ymm2
    vmovupd 16(%r12), %ymm3
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r13)
    add $32, %r12
    add $32, %r13
    dec %r9
    jnz .La_vec
.La_tail:
    mov %r10, %r8
    shl $2, %r8
    add $1, %r8            # i = 1 + 4*vector_count
.La_tail_loop:
    cmp %r14, %r8
    jg .La_tail_end
    lea -8(%rcx, %r8, 8), %rax
    vmovsd (%rax), %xmm1
    vmovsd (%rcx, %r8, 8), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    lea 8(%rcx, %r8, 8), %rax
    vmovsd (%rax), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmulsd .Lc_scalar(%rip), %xmm1, %xmm1
    vmovsd %xmm1, (%rdx, %r8, 8)
    inc %r8
    jmp .La_tail_loop
.La_tail_end:

    dec %rdi
    jnz .Ltloop

    vzeroupper
    pop %r14
    pop %r13
    pop %r12
    ret
.size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lc:
    .double 0.3333333333333333
.Lc_scalar:
    .double 0.3333333333333333
