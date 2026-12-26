.text
.globl trmm
.type trmm,@function

trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    testq %rdi, %rdi
    jle .Ldone
    testq %rsi, %rsi
    jle .Ldone

    movq %rdi, %r8        # m
    movq %rsi, %r9        # n
    movq %rdx, %r10       # A
    movq %rcx, %r11       # B

    xorq %r12, %r12       # i = 0

.Lrow_loop:
    cmpq %r8, %r12
    jge .Lrows_done

    # pointer to B[i]: r13 = B + i*n*8
    movq %r12, %r13
    imulq %r9, %r13
    leaq (%r11, %r13, 8), %r13   # r13 = &B[i*n]

    # inner loop over k = i+1 .. m-1
    leaq 1(%r12), %r14          # k = i+1

.Lk_loop:
    cmpq %r8, %r14
    jge .Lk_done

    # A[k][i] = A[k*m + i]
    movq %r14, %rax
    imulq %r8, %rax
    addq %r12, %rax
    movsd (%r10, %rax, 8), %xmm1   # xmm1 = A[k][i]

    # pointer to B[k]: &B[k*n]
    movq %r14, %r15
    imulq %r9, %r15
    leaq (%r11, %r15, 8), %r15      # r15 = &B[k*n]

    # broadcast A[k][i] into ymm2
    vbroadcastsd %xmm1, %ymm2

    xorq %rbx, %rbx                 # j = 0

    movq %r9, %rcx
    andq $-4, %rcx                  # n rounded down to multiple of 4

.Lj_vec:
    cmpq %rcx, %rbx
    jge .Lj_vec_done

    vmovupd (%r13, %rbx, 8), %ymm3     # B[i][j..j+3]
    vmovupd (%r15, %rbx, 8), %ymm4     # B[k][j..j+3]
    vfmadd231pd %ymm2, %ymm4, %ymm3    # ymm3 = ymm2*ymm4+ymm3
    vmovupd %ymm3, (%r13, %rbx, 8)

    addq $4, %rbx
    jmp .Lj_vec

.Lj_vec_done:
.Lj_scalar:
    cmpq %r9, %rbx
    jge .Lj_scalar_done

    movsd (%r15, %rbx, 8), %xmm5
    mulsd %xmm1, %xmm5
    addsd (%r13, %rbx, 8), %xmm5
    movsd %xmm5, (%r13, %rbx, 8)

    incq %rbx
    jmp .Lj_scalar

.Lj_scalar_done:
    incq %r14
    jmp .Lk_loop

.Lk_done:
    # multiply row i by alpha
    xorq %rbx, %rbx
    movq %r9, %rcx
    andq $-4, %rcx

    vbroadcastsd %xmm0, %ymm6         # alpha broadcast (xmm0 holds alpha, caller passed in xmm0)

.Lalpha_vec:
    cmpq %rcx, %rbx
    jge .Lalpha_vec_done

    vmovupd (%r13, %rbx, 8), %ymm7
    vmulpd %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r13, %rbx, 8)

    addq $4, %rbx
    jmp .Lalpha_vec

.Lalpha_vec_done:
.Lalpha_scalar:
    cmpq %r9, %rbx
    jge .Lalpha_scalar_done

    movsd (%r13, %rbx, 8), %xmm7
    mulsd %xmm0, %xmm7
    movsd %xmm7, (%r13, %rbx, 8)

    incq %rbx
    jmp .Lalpha_scalar

.Lalpha_scalar_done:
    incq %r12
    jmp .Lrow_loop

.Lrows_done:
.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size trmm, .-trmm
