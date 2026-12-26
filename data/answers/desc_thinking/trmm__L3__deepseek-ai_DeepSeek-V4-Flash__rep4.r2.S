    .text
    .globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
trmm:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B

    # i loop: 0 .. m-1
    xorl %r8d, %r8d
.L_i:
    cmpq %r12, %r8
    jge .L_done

    # r9 = &B[i][0] = B + i*n
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%r15,%rax,8), %r9

    # j loop
    xorl %r10d, %r10d
.L_j:
    # vectorized: process 4 j's if possible
    leaq 4(%r10), %rax
    cmpq %r13, %rax
    jg .L_j_scalar

    # load B[i][j..j+3]
    vmovupd (%r9,%r10,8), %ymm1

    # k = i+1 .. m-1
    leaq 1(%r8), %r11
.L_k_vec:
    cmpq %r12, %r11
    jge .L_done_k_vec

    # A[k][i]
    movq %r11, %rax
    imulq %r12, %rax
    addq %r8, %rax
    movsd (%r14,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # B[k][j..j+3]
    movq %r11, %rax
    imulq %r13, %rax
    addq %r10, %rax
    vmovupd (%r15,%rax,8), %ymm3

    vmulpd %ymm3, %ymm2, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    incq %r11
    jmp .L_k_vec
.L_done_k_vec:

    # scale by alpha
    vbroadcastsd %xmm0, %ymm0
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r9,%r10,8)

    addq $4, %r10
    jmp .L_j

.L_j_scalar:
    # leftover j's (0..3)
.L_j_scalar_loop:
    cmpq %r13, %r10
    jge .L_next_i

    movsd (%r9,%r10,8), %xmm1

    leaq 1(%r8), %r11
.L_k_scalar:
    cmpq %r12, %r11
    jge .L_done_k_scalar

    movq %r11, %rax
    imulq %r12, %rax
    addq %r8, %rax
    movsd (%r14,%rax,8), %xmm2

    movq %r11, %rax
    imulq %r13, %rax
    addq %r10, %rax
    movsd (%r15,%rax,8), %xmm3

    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1

    incq %r11
    jmp .L_k_scalar
.L_done_k_scalar:

    mulsd %xmm0, %xmm1
    movsd %xmm1, (%r9,%r10,8)

    incq %r10
    jmp .L_j_scalar_loop

.L_next_i:
    incq %r8
    jmp .L_i

.L_done:
    vzeroupper
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
