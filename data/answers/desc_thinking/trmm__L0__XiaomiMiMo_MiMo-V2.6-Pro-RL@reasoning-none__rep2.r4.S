.globl trmm
.text
trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rcx = A, rdx = B
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    vmovddup %xmm0, %xmm1
    vinsertf128 $1, %xmm1, %ymm1, %ymm1    # ymm1 = [alpha, alpha, alpha, alpha]

    leaq (,%rdi,8), %r14                   # r14 = 8*m (column stride of A)
    movq %rdi, %r8
    imulq %rdi, %r8
    leaq (%rcx,%r8,8), %r8                 # r8 = A_end = &A[m][0]

    leaq (,%rsi,8), %r15                   # r15 = 8*n (row stride of B)
    movq %rsi, %rbx
    andq $-4, %rbx                         # rbx = (n / 4) * 4
    imulq %r15, %rdi                       # rdi = 8*m*n (B_end offset)

    movq %r9, %r9                          # no-op clean up
    xorq %r9, %r9                          # r9 = i
    leaq (%rdx,%rdi), %rdi                 # rdi = B_end

.Li:
    cmpq %r8, %rcx
    jge .Ldone

    xorq %r11, %r11                        # j = 0 (byte offset)

.Lj4:
    cmpq %rbx, %r11
    jae .Ltail

    vmovupd (%rdx,%r11), %ymm0             # acc = B[i][j..j+3]
    movq %rcx, %r12                        # p = &A[i+1][i]
    movq %rdi, %r13                        # q = &B[i+1][0]

.Lk4:
    cmpq %rdi, %r13
    jae .Lk4done
    vmovddup (%r12), %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2    # broadcast A[k][i]
    vfmadd231pd (%r13,%r11), %ymm2, %ymm0  # acc += A[k][i] * B[k][j..j+3]
    addq %r14, %r12
    addq %r15, %r13
    jmp .Lk4

.Lk4done:
    vmulpd %ymm0, %ymm1, %ymm0             # alpha * acc
    vmovupd %ymm0, (%rdx,%r11)
    addq $32, %r11
    jmp .Lj4

.Ltail:
    cmpq %r15, %r11
    jae .Lnexti

    vmovsd (%rdx,%r11), %xmm0              # acc = B[i][j]
    movq %rcx, %r12
    movq %rdi, %r13

.Lk1:
    cmpq %rdi, %r13
    jae .Lk1done
    vmovsd (%r12), %xmm2
    vfmadd231sd (%r13,%r11), %xmm2, %xmm0
    addq %r14, %r12
    addq %r15, %r13
    jmp .Lk1

.Lk1done:
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%r11)
    addq $8, %r11
    jmp .Ltail

.Lnexti:
    addq %r14, %rcx                        # advance to &A[i+1][i+1]
    addq %r15, %rdx                        # advance to B[i+1]
    jmp .Li

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
