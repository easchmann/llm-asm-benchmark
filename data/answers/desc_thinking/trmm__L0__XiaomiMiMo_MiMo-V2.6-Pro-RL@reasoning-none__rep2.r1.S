.globl trmm

.text
trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rcx = A, rdx = B
    vmovddup %xmm0, %xmm0
    leaq (,%rdi,8), %rax           # rax = 8*m
    leaq (,%rsi,8), %r9            # r9 = 8*n
    movq %rdx, %r8                 # r8 = &B[i][j]
    leaq 0(%rdx,%rax), %r12        # r12 = &A[(0+1)*m+0] = A+8*m (A_col pointer)
    xorq %r11, %r11                # r11 = i

.Li:
    cmpq %rdi, %r11
    jge .Lret

    movq %rsi, %r10
    andq $-2, %r10                 # r10 = n & ~1 (vector count)
    xorq %r14, %r14                # r14 = j

    # vector part
.Ljv:
    cmpq %r10, %r14
    jge .Lscalar

    vmovupd 0(%r8,%r14,8), %ymm1
    movq %r12, %rcx
    leaq 0(%r8,%r14,8), %r13
    addq %r9, %r13
    movq %rdi, %rbx
    subq %r11, %rbx
    decq %rbx
.Lkv:
    testq %rbx, %rbx
    jle .Lkve
    vmovddup (%rcx), %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2
    vmovupd (%r13), %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm1
    addq %rax, %rcx
    addq %r9, %r13
    decq %rbx
    jmp .Lkv
.Lkve:
    vmulpd %ymm1, %ymm0, %ymm1
    vmovupd %ymm1, 0(%r8,%r14,8)
    addq $2, %r14
    jmp .Ljv

.Lscalar:
    movq %r10, %r14
.Lj:
    cmpq %rsi, %r14
    jge .Lnexti
    vmovsd 0(%r8,%r14,8), %xmm1
    movq %r12, %rcx
    leaq 0(%r8,%r14,8), %r13
    addq %r9, %r13
    movq %rdi, %rbx
    subq %r11, %rbx
    decq %rbx
.Lks:
    testq %rbx, %rbx
    jle .Lkse
    vmovsd (%rcx), %xmm2
    vmovsd (%r13), %xmm3
    vfmadd231sd %xmm3, %xmm2, %xmm1
    addq %rax, %rcx
    addq %r9, %r13
    decq %rbx
    jmp .Lks
.Lkse:
    vmulsd %xmm1, %xmm0, %xmm1
    vmovsd %xmm1, 0(%r8,%r14,8)
    incq %r14
    jmp .Lj

.Lnexti:
    addq %r9, %r8
    leaq 8(%r12,%rax), %r12
    incq %r11
    jmp .Li

.Lret:
    ret
