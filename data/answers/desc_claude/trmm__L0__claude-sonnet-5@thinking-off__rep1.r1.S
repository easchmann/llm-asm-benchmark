.text
.globl trmm
.type trmm,@function
trmm:
    # args: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    pushq %r12
    pushq %r13

    testq %rdi, %rdi
    jle .Ldone
    testq %rsi, %rsi
    jle .Ldone

    # broadcast alpha into ymm1
    vmovsd %xmm0, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm1

    xorq %r8, %r8          # i = 0
.Lrow_loop:
    # i in r8
    cmpq %rdi, %r8
    jge .Ldone

    movq %r8, %r9
    imulq %rsi, %r9        # r9 = i*n (row offset in B, elements)
    leaq (%rcx,%r9,8), %r11 # r11 = &B[i*n]  (base for row i, elements)

    xorq %r10, %r10        # j = 0

.Lcol_loop4:
    movq %rsi, %rax
    subq %r10, %rax
    cmpq $4, %rax
    jl .Lcol_loop1_setup

    # process 4 columns starting at j = r10
    vxorpd %ymm2, %ymm2, %ymm2   # accumulator

    leaq (%r11,%r10,8), %r12     # &B[i*n + j]

    movq %r8, %r13
    incq %r13                     # k = i+1
.Lk_loop4:
    cmpq %rdi, %r13
    jge .Lk_done4

    # A[k*m+i] -> scalar, broadcast
    movq %r13, %rax
    imulq %rdi, %rax
    addq %r8, %rax
    vmovsd (%rdx,%rax,8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # B[k*n + j .. j+3]
    movq %r13, %rax
    imulq %rsi, %rax
    addq %r10, %rax
    leaq (%rcx,%rax,8), %rax
    vmovupd (%rax), %ymm4

    vfmadd231pd %ymm4, %ymm3, %ymm2

    incq %r13
    jmp .Lk_loop4

.Lk_done4:
    vmovupd (%r12), %ymm5
    vaddpd %ymm2, %ymm5, %ymm5
    vmulpd %ymm1, %ymm5, %ymm5
    vmovupd %ymm5, (%r12)

    addq $4, %r10
    jmp .Lcol_loop4

.Lcol_loop1_setup:
.Lcol_loop1:
    cmpq %rsi, %r10
    jge .Lrow_next

    xorpd %xmm2, %xmm2

    leaq (%r11,%r10,8), %r12

    movq %r8, %r13
    incq %r13
.Lk_loop1:
    cmpq %rdi, %r13
    jge .Lk_done1

    movq %r13, %rax
    imulq %rdi, %rax
    addq %r8, %rax
    movsd (%rdx,%rax,8), %xmm3

    movq %r13, %rax
    imulq %rsi, %rax
    addq %r10, %rax
    movsd (%rcx,%rax,8), %xmm4

    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    incq %r13
    jmp .Lk_loop1

.Lk_done1:
    movsd (%r12), %xmm5
    addsd %xmm2, %xmm5
    mulsd %xmm0, %xmm5
    movsd %xmm5, (%r12)

    incq %r10
    jmp .Lcol_loop1

.Lrow_next:
    incq %r8
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r13
    popq %r12
    ret

    .size trmm,.-trmm
