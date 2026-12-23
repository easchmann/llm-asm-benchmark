/* axpy: y[i] = a*x[i] + y[i], for i = 0 .. n-1
   System V AMD64: n=%rdi, a=%xmm0, x=%rsi, y=%rdx   */

        .text
        .globl  axpy
        .type   axpy, @function
axpy:
        xorl    %ecx, %ecx              # i = 0
        movq    %rdi, %rax
        andq    $-4, %rax               # vector limit = n & ~3
        vbroadcastsd %xmm0, %ymm0       # ymm0 = a in all four lanes
                                        # (xmm0 low lane still holds a)

        testq   %rax, %rax              # test vector loop condition
        jz      .Lscalar

/* vector part: 4 doubles per iteration */
.Lvec:
        vmovupd (%rsi,%rcx,8), %ymm1    # ymm1 = x[i..i+3]
        vmulpd  %ymm0, %ymm1, %ymm1     # ymm1 = a * x[i..i+3]
        vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1  # ymm1 += y[i..i+3]
        vmovupd %ymm1, (%rdx,%rcx,8)    # y[i..i+3] = ymm1
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Lvec

/* scalar tail: remaining n mod 4 elements */
.Lscalar:
        cmpq    %rdi, %rcx              # test scalar loop condition
        jae     .Ldone
.Lsloop:
        vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1    # xmm1 = a * x[i]
        vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1    # xmm1 += y[i]
        vmovsd  %xmm1, (%rdx,%rcx,8)           # y[i] = xmm1
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lsloop

.Ldone:
        vzeroupper
        ret
        .size   axpy, .-axpy

        .section .note.GNU-stack,"",@progbits
