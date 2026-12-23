.text
.globl trmm
.type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# SysV AMD64: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    vbroadcastsd %xmm0, %ymm1      # ymm1 = {alpha,alpha,alpha,alpha}; low 64 of xmm1 = alpha

    movq %rsi, %r8
    shlq $3, %r8                   # r8 = n*8  (row stride of B, bytes)
    movq %rdi, %r9
    shlq $3, %r9                   # r9 = m*8  (row stride of A, bytes)
    movq %rsi, %r10
    andq $-4, %r10                 # r10 = n rounded down to multiple of 4

    xorq %r12, %r12                # i = 0
    movq %rcx, %r15                # r15 = pointer to B[i][0], starts at B (i=0)

.Lrow_loop:
    cmpq %rdi, %r12
    jge .Lend_rows

    xorq %r13, %r13                # j = 0

.Lcol_vec:
    cmpq %r10, %r13
    jge .Lcol_tail_setup

    vmovupd (%r15,%r13,8), %ymm2   # acc = B[i][j..j+3]

    leaq 1(%r12), %r14             # k = i+1

.Linner_vec:
    cmpq %rdi, %r14
    jge .Linner_vec_done

    movq %r14, %rax
    imulq %r9, %rax
    addq %rdx, %rax
    leaq (%rax,%r12,8), %rax       # &A[k][i]
    vbroadcastsd (%rax), %ymm3     # broadcast A[k][i]

    movq %r14, %rbx
    imulq %r8, %rbx
    addq %rcx, %rbx
    leaq (%rbx,%r13,8), %rbx       # &B[k][j]
    vmovupd (%rbx), %ymm4

    vfmadd231pd %ymm3, %ymm4, %ymm2   # acc += A[k][i] * B[k][j..j+3]

    incq %r14
    jmp .Linner_vec

.Linner_vec_done:
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r15,%r13,8)

    addq $4, %r13
    jmp .Lcol_vec

.Lcol_tail_setup:
.Lcol_tail:
    cmpq %rsi, %r13
    jge .Lrow_next

    vmovsd (%r15,%r13,8), %xmm2

    leaq 1(%r12), %r14

.Linner_tail:
    cmpq %rdi, %r14
    jge .Linner_tail_done

    movq %r14, %rax
    imulq %r9, %rax
    addq %rdx, %rax
    leaq (%rax,%r12,8), %rax
    vmovsd (%rax), %xmm3

    movq %r14, %rbx
    imulq %r8, %rbx
    addq %rcx, %rbx
    leaq (%rbx,%r13,8), %rbx
    vmovsd (%rbx), %xmm4

    vfmadd231sd %xmm3, %xmm4, %xmm2

    incq %r14
    jmp .Linner_tail

.Linner_tail_done:
    vmulsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r15,%r13,8)

    incq %r13
    jmp .Lcol_tail

.Lrow_next:
    incq %r12
    addq %r8, %r15
    jmp .Lrow_loop

.Lend_rows:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size trmm, .-trmm
