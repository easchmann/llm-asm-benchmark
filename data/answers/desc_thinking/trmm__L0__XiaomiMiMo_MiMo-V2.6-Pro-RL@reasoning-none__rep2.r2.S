.globl trmm

.text
trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rcx = A, rdx = B
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    vmovddup %xmm0, %xmm0          # ymm0 = [alpha, alpha, alpha, alpha]
    movq %rsi, %r8
    andq $-4, %r8                  # r8 = n4 = n & ~3
    leaq (,%rdi,8), %r14           # r14 = 8*m (col stride for A)
    leaq (,%rsi,8), %r15           # r15 = 8*n (col stride for B)

    xorq %r9, %r9                  # r9 = i

.Li:
    cmpq %rdi, %r9
    jge .Ldone

    leaq 1(%r9), %r10              # r10 = i+1
    cmpq %rdi, %r10
    jge .Lscale                    # no rows below i

    xorq %r11, %r11                # r11 = j

.Lj4:
    cmpq %r8, %r11
    jge .Lj1

    leaq 0(%rdx,%r11,8), %rax      # rax = &B[i][j]
    vmovupd (%rax), %ymm1          # acc = B[i][j..j+3]
    movq %r10, %rbx                # rbx = k
    leaq 0(%rcx,%r9,8), %r12       # r12 = &A[k0][i]  (k0 = i+1)

.Lk4:
    cmpq %rdi, %rbx
    jge .Lk4done
    vmovddup (%r12), %xmm2         # broadcast A[k][i]
    vinsertf128 $1, %xmm2, %ymm2, %ymm2
    leaq 0(%rdx,%rbx,8), %r13
    vfmadd231pd (%r13,%r11,8), %ymm2, %ymm1
    addq %r14, %r12
    incq %rbx
    jmp .Lk4

.Lk4done:
    vmulpd %ymm1, %ymm0, %ymm1
    vmovupd %ymm1, (%rax)
    addq $4, %r11
    jmp .Lj4

.Lj1:
    cmpq %rsi, %r11
    jge .Lscale

    leaq 0(%rdx,%r11,8), %rax      # rax = &B[i][j]
    vmovsd (%rax), %xmm1           # acc = B[i][j]
    movq %r10, %rbx                # rbx = k
    leaq 0(%rcx,%r9,8), %r12       # r12 = &A[k0][i]

.Lk1:
    cmpq %rdi, %rbx
    jge .Lk1done
    vmovsd (%r12), %xmm2
    leaq 0(%rdx,%rbx,8), %r13
    vfmadd231sd (%r13,%r11,8), %xmm2, %xmm1
    addq %r14, %r12
    incq %rbx
    jmp .Lk1

.Lk1done:
    vmulsd %xmm1, %xmm0, %xmm1
    vmovsd %xmm1, (%rax)
    incq %r11
    jmp .Lj1

.Lscale:
    incq %r9
    jmp .Li

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
