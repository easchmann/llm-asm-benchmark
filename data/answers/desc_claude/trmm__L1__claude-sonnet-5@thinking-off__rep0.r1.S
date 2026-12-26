.globl trmm
.type trmm,@function

trmm:
    # args: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    vmovddup %xmm0, %xmm15        # broadcast alpha into xmm15 (low 2)
    vinsertf128 $1, %xmm15, %ymm15, %ymm15   # ymm15 = alpha,alpha,alpha,alpha

    movq    %rdi, %r8             # r8 = m
    movq    %rsi, %r9             # r9 = n
    movq    %rdx, %r10            # r10 = A
    movq    %rcx, %r11            # r11 = B

    xorq    %rbx, %rbx            # rbx = i, row index

.Lrow_loop:
    cmpq    %r8, %rbx
    jge     .Ldone

    # rowB_i = B + i*n*8
    movq    %rbx, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %r12   # r12 = pointer to B[i][0]

    # process columns j in chunks of 4 (AVX, 256-bit = 4 doubles)
    xorq    %r13, %r13            # j = 0

.Lcol_loop4:
    movq    %r9, %rax
    subq    %r13, %rax
    cmpq    $4, %rax
    jl      .Lcol_loop1_start

    # load B[i][j..j+3] into ymm0
    vmovupd (%r12,%r13,8), %ymm0

    # accumulate sum over k = i+1 .. m-1 of A[k][i]*B[k][j..j+3]
    movq    %rbx, %r14
    incq    %r14                  # k = i+1

.Lk_loop4:
    cmpq    %r8, %r14
    jge     .Lk_loop4_done

    # A[k][i] address = A + k*m*8 + i*8
    movq    %r14, %rax
    imulq   %r8, %rax
    addq    %rbx, %rax
    vmovsd  (%r10,%rax,8), %xmm1
    vmovddup %xmm1, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1    # broadcast A[k][i] to ymm1

    # B[k][j..j+3] address
    movq    %r14, %rax
    imulq   %r9, %rax
    addq    %r13, %rax
    vmovupd (%r11,%rax,8), %ymm2

    vfmadd231pd %ymm1, %ymm2, %ymm0   # ymm0 += ymm1*ymm2

    incq    %r14
    jmp     .Lk_loop4

.Lk_loop4_done:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%r13,8)

    addq    $4, %r13
    jmp     .Lcol_loop4

.Lcol_loop1_start:
    cmpq    %r9, %r13
    jge     .Lrow_next

.Lcol_loop1:
    cmpq    %r9, %r13
    jge     .Lrow_next

    vmovsd  (%r12,%r13,8), %xmm0

    movq    %rbx, %r14
    incq    %r14

.Lk_loop1:
    cmpq    %r8, %r14
    jge     .Lk_loop1_done

    movq    %r14, %rax
    imulq   %r8, %rax
    addq    %rbx, %rax
    vmovsd  (%r10,%rax,8), %xmm1

    movq    %r14, %rax
    imulq   %r9, %rax
    addq    %r13, %rax
    vmovsd  (%r11,%rax,8), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq    %r14
    jmp     .Lk_loop1

.Lk_loop1_done:
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%r13,8)

    incq    %r13
    jmp     .Lcol_loop1

.Lrow_next:
    incq    %rbx
    jmp     .Lrow_loop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
