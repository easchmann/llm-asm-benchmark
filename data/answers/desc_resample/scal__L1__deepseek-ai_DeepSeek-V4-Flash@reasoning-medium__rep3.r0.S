    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    movq %rdi, %rcx        # rcx = n
    testq %rcx, %rcx
    jle .Ldone             # if n <= 0, do nothing

    vbroadcastsd %xmm0, %ymm1   # ymm1 = [a, a, a, a]

    leaq (%rsi), %rdx      # rdx = x (pointer)
    movq %rcx, %rax
    shrq $2, %rax          # number of 4-element groups = n/4
    testq %rax, %rax
    jz .Lscalar

    .Lvector_loop:
        vmovupd (%rdx), %ymm0
        vmulpd %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx)
        addq $32, %rdx
        decq %rax
        jnz .Lvector_loop

    .Lscalar:
    # process remaining 0-3 elements
    movq %rcx, %rax
    andq $3, %rax           # remainder
    testq %rax, %rax
    jz .Ldone

    .Lscalar_loop:
        movsd (%rdx), %xmm0
        mulsd %xmm1, %xmm0
        movsd %xmm0, (%rdx)
        addq $8, %rdx
        decq %rax
        jnz .Lscalar_loop

    .Ldone:
        vzeroupper
        ret
    .size scal, .-scal
