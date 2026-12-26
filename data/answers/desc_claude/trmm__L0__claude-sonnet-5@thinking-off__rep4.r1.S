.text
.globl trmm
.type trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    testq %rdi, %rdi
    jle .Ldone
    testq %rsi, %rsi
    jle .Ldone

    pushq %r12
    pushq %r13
    pushq %r14

    # Loop over i from 0 to m-1
    xorq %r8, %r8            # i = 0

.Li_loop:
    cmpq %rdi, %r8
    jge .Lall_done

    # inner loop over j from 0 to n-1
    xorq %r9, %r9             # j = 0

.Lj_loop:
    cmpq %rsi, %r9
    jge .Lj_done

    # compute &B[i*n + j]
    movq %r8, %r10
    imulq %rsi, %r10
    addq %r9, %r10             # r10 = i*n + j
    leaq (%rcx,%r10,8), %r11    # r11 = &B[i*n+j]

    vmovsd (%r11), %xmm1        # xmm1 = B[i*n+j]

    # k loop: k = i+1 .. m-1
    leaq 1(%r8), %r12           # k = i+1
.Lk_loop:
    cmpq %rdi, %r12
    jge .Lk_done

    # A[k*m + i]
    movq %r12, %r13
    imulq %rdi, %r13
    addq %r8, %r13
    vmovsd (%rdx,%r13,8), %xmm2

    # B[k*n + j]
    movq %r12, %r14
    imulq %rsi, %r14
    addq %r9, %r14
    vmovsd (%rcx,%r14,8), %xmm3

    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1

    incq %r12
    jmp .Lk_loop

.Lk_done:
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r11)

    incq %r9
    jmp .Lj_loop

.Lj_done:
    incq %r8
    jmp .Li_loop

.Lall_done:
    popq %r14
    popq %r13
    popq %r12

.Ldone:
    ret

.size trmm, .-trmm
