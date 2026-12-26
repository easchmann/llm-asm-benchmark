.text
.globl trmm
.type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    movq %rdi, %r8          # m
    movq %rsi, %r9          # n
    movq %rdx, %r10         # A
    movq %rcx, %r11         # B

    # broadcast alpha into ymm1 (4 doubles) and xmm1 for tail
    vmovsd %xmm0, %xmm0, %xmm0
    vmovddup %xmm0, %xmm1        # xmm1 = [alpha, alpha]
    vinsertf128 $1, %xmm1, %ymm1, %ymm1  # ymm1 = [alpha x4]

    xorq %rbx, %rbx          # i = 0
.row_loop:
    cmpq %r8, %rbx
    jge .done

    # row pointer for B[i]: Bi = B + i*n*8
    movq %rbx, %rax
    imulq %r9, %rax
    leaq (%r11,%rax,8), %r12    # r12 = &B[i][0]

    # j loop, process in chunks of 4 doubles using ymm accumulator
    xorq %rdx, %rdx             # j = 0 (reuse rdx, A ptr already saved in r10)

.col_loop4:
    movq %r9, %rax
    subq %rdx, %rax
    cmpq $4, %rax
    jl .col_loop1

    # load B[i][j..j+3] into ymm2
    vmovupd (%r12,%rdx,8), %ymm2

    # k loop from i+1 to m-1
    leaq 1(%rbx), %r13          # k = i+1
.k_loop4:
    cmpq %r8, %r13
    jge .k_loop4_done

    # A[k][i] : A + k*m*8 + i*8
    movq %r13, %rax
    imulq %r8, %rax
    addq %rbx, %rax
    leaq (%r10,%rax,8), %r14
    vmovsd (%r14), %xmm3
    vmovddup %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3   # broadcast A[k][i] to ymm3

    # B[k][j..j+3] : B + k*n*8 + j*8
    movq %r13, %rax
    imulq %r9, %rax
    addq %rdx, %rax
    leaq (%r11,%rax,8), %r15
    vmovupd (%r15), %ymm4

    vfmadd231pd %ymm3, %ymm4, %ymm2    # ymm2 += ymm3*ymm4  (A*B)

    incq %r13
    jmp .k_loop4

.k_loop4_done:
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rdx,8)

    addq $4, %rdx
    jmp .col_loop4

.col_loop1:
    cmpq %r9, %rdx
    jge .row_next

    vmovsd (%r12,%rdx,8), %xmm2

    leaq 1(%rbx), %r13
.k_loop1:
    cmpq %r8, %r13
    jge .k_loop1_done

    movq %r13, %rax
    imulq %r8, %rax
    addq %rbx, %rax
    leaq (%r10,%rax,8), %r14
    vmovsd (%r14), %xmm3

    movq %r13, %rax
    imulq %r9, %rax
    addq %rdx, %rax
    leaq (%r11,%rax,8), %r15
    vmovsd (%r15), %xmm4

    vfmadd231sd %xmm3, %xmm4, %xmm2

    incq %r13
    jmp .k_loop1

.k_loop1_done:
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r12,%rdx,8)

    incq %rdx
    jmp .col_loop1

.row_next:
    incq %rbx
    jmp .row_loop

.done:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size trmm, .-trmm
