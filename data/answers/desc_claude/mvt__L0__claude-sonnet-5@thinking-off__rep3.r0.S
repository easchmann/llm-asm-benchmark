# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A

.globl mvt
.text
.type mvt,@function

mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    # Save args in callee-saved registers for use across both loops
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r14      # n
    movq    %rsi, %r15      # x1
    movq    %rdx, %r12      # x2
    movq    %rcx, %r13      # y_1
    movq    %r8,  %rbx      # y_2
    movq    %r9,  %rbp      # A

    # ---------- First loop: x1[i] += sum_j A[i*n+j] * y_1[j] ----------
    xorq    %r10, %r10      # i = 0
.Louter1:
    cmpq    %r14, %r10
    jge     .Lfirst_done

    movq    %r10, %rax
    imulq   %r14, %rax      # i*n
    leaq    (%rbp, %rax, 8), %rdi   # pointer to A[i*n]
    movq    %r13, %rsi      # y_1 pointer

    xorq    %rcx, %rcx      # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r14, %r8
    andq    $-4, %r8         # n rounded down to multiple of 4

.Linner1_vec:
    cmpq    %r8, %rcx
    jge     .Linner1_tail_setup
    vmovupd (%rdi, %rcx, 8), %ymm1
    vmovupd (%rsi, %rcx, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rcx
    jmp     .Linner1_vec

.Linner1_tail_setup:
    # horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vzeroupper

.Linner1_tail:
    cmpq    %r14, %rcx
    jge     .Linner1_store
    vmovsd  (%rdi, %rcx, 8), %xmm1
    vmovsd  (%rsi, %rcx, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Linner1_tail

.Linner1_store:
    vmovsd  (%r15, %r10, 8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15, %r10, 8)

    incq    %r10
    jmp     .Louter1

.Lfirst_done:
    # ---------- Second loop: x2[i] += sum_j A[j*n+i] * y_2[j] ----------
    xorq    %r10, %r10      # i = 0
.Louter2:
    cmpq    %r14, %r10
    jge     .Lsecond_done

    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rcx, %rcx      # j = 0

.Linner2:
    cmpq    %r14, %rcx
    jge     .Linner2_store
    movq    %rcx, %rax
    imulq   %r14, %rax      # j*n
    addq    %r10, %rax      # j*n + i
    vmovsd  (%rbp, %rax, 8), %xmm1
    vmovsd  (%rbx, %rcx, 8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .Linner2

.Linner2_store:
    vmovsd  (%r12, %r10, 8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12, %r10, 8)

    incq    %r10
    jmp     .Louter2

.Lsecond_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx

.Ldone:
    ret

.size mvt,.-mvt
