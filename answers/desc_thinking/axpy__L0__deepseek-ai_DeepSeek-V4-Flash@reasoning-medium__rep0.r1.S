.file "axpy.s"
.text
.globl axpy
.type axpy, @function

axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    vbroadcastsd %xmm0, %ymm0       # ymm0 = [a, a, a, a]

    xorl %r8d, %r8d                 # i = 0 (index offset in elements)

    movq %rdi, %rcx
    shrq $2, %rcx                   # rcx = n / 4
    je .Ltail                       # if n < 4, skip vector loop

.Lvector_loop:
    vmovupd (%rsi,%r8,8), %ymm1     # x[i : i+3]
    vmovupd (%rdx,%r8,8), %ymm2     # y[i : i+3]
    vmulpd  %ymm0, %ymm1, %ymm3     # ymm3 = a * x[i]
    vaddpd  %ymm2, %ymm3, %ymm3     # ymm3 = a*x[i] + y[i]
    vmovupd %ymm3, (%rdx,%r8,8)     # store back to y
    addq $4, %r8
    decq %rcx
    jne .Lvector_loop

.Ltail:
    movq %rdi, %rax
    subq %r8, %rax                  # remaining = n - i
    jz .Ldone

    movq %rax, %rcx
.Lscalar_loop:
    movsd (%rsi,%r8,8), %xmm1       # x[i]
    movsd (%rdx,%r8,8), %xmm2       # y[i]
    mulsd %xmm0, %xmm1              # a * x[i]
    addsd %xmm2, %xmm1              # + y[i]
    movsd %xmm1, (%rdx,%r8,8)       # y[i] = result
    incq %r8
    decq %rcx
    jne .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy

.section .note.GNU-stack,"",@progbits
