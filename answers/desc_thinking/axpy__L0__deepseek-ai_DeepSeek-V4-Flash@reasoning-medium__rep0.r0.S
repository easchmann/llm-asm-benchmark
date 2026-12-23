.file "axpy.s"
.text
.globl axpy
.type axpy, @function
axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    vbroadcastsd %xmm0, %ymm0       # ymm0 = [a, a, a, a]

    # Vector loop for 4 elements at a time
    movq %rdi, %rcx                 # rcx = n
    shrq $2, %rcx                   # rcx = n / 4 (floor)
    je .Lscalar_remainder           # if no full 4-element chunks, go scalar

    xorl %r8d, %r8d                 # i = 0 (index offset in elements)

.Lvector_loop:
    vmovupd (%rsi,%r8,8), %ymm1     # load x[i:i+3]
    vmovupd (%rdx,%r8,8), %ymm2     # load y[i:i+3]
    vfmadd231pd %ymm1, %ymm0, %ymm2 # ymm2 = a*x + y
    vmovupd %ymm2, (%rdx,%r8,8)     # store result
    addq $4, %r8                    # i += 4
    decq %rcx
    jne .Lvector_loop

.Lscalar_remainder:
    movq %rdi, %rax
    subq %r8, %rax                  # remaining = n - i
    testq %rax, %rax
    je .Ldone

    movq %rax, %rcx                 # loop counter for remaining elements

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
