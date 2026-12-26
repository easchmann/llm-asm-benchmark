    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Save callee-saved registers we will use
    pushq %rbx
    pushq %r12

    # rdi = m, rsi = n, rdx = A, rcx = B
    # xmm0 = alpha

    # Broadcast alpha into ymm0 (for vector ops)
    vbroadcastsd %xmm0, %ymm0

    # r12 = n rounded down to multiple of 4
    movq %rsi, %r12
    andq $-4, %r12

    # Iterate rows i = 0 .. m-1
    xorl %r9d, %r9d          # i = 0

.Lrow_loop:
    cmpq %rdi, %r9
    jge .Ldone

    # Set r8 = B + 8 * n * i
    movq %rcx, %r8
    movq %r9, %rax
    imulq %rsi, %rax         # i * n
    shlq $3, %rax            # * 8
    addq %rax, %r8

    # k loop: for k = i+1 to m-1
    leaq 1(%r9), %r11        # k = i+1

.Lk_loop:
    cmpq %rdi, %r11
    jge .Lscaling

    # Compute A[k][i] address = A + 8*(k*m + i)
    movq %rdx, %rax
    movq %r11, %rcx
    imulq %rdi, %rcx         # k * m
    addq %r9, %rcx           # k*m + i
    shlq $3, %rcx            # * 8
    addq %rcx, %rax

    # Broadcast A[k][i] into ymm2
    vbroadcastsd (%rax), %ymm2

    # r10 = B + 8 * n * k
    movq %rcx, %r10
    movq %rsi, %rbx          # use rbx temporarily
    imulq %r11, %rbx         # k * n
    shlq $3, %rbx            # * 8
    addq %rbx, %r10
    movq %rcx, %rbx          # save original?  We'll just reuse.

    # Vector: process j = 0 .. r12-1 by 4
    xorl %ebx, %ebx          # j = 0

.Lvector_j:
    cmpq %r12, %rbx
    jge .Lscalar_j

    vmovupd (%r8,%rbx,8), %ymm3
    vmovupd (%r10,%rbx,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq $4, %rbx
    jmp .Lvector_j

.Lscalar_j:
    # Scalar tail: j = r12 .. n-1
.Lscalar_tail:
    cmpq %rsi, %rbx
    jge .Ldone_k

    movq (%r8,%rbx,8), %xmm3
    movq (%r10,%rbx,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm4, %xmm3, %xmm3
    movq %xmm3, (%r8,%rbx,8)

    incq %rbx
    jmp .Lscalar_tail

.Ldone_k:
    incq %r11
    jmp .Lk_loop

.Lscaling:
    # Scale row i by alpha (vector part)
    xorl %ebx, %ebx
.Lscale_vec:
    cmpq %r12, %rbx
    jge .Lscale_scalar

    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)

    addq $4, %rbx
    jmp .Lscale_vec

.Lscale_scalar:
    cmpq %rsi, %rbx
    jge .Lnext_row

    vmovsd (%r8,%rbx,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)

    incq %rbx
    jmp .Lscale_scalar

.Lnext_row:
    incq %r9
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r12
    popq %rbx
    ret
    .size trmm, .-trmm
