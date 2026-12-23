/*
 * long cholesky(long n, double *A)
 *
 * rdi = n, rsi = A
 *
 * for j in 0 to n-1:
 *   d = A[j][j] - sum_{k=0}^{j-1} A[j][k]^2
 *   if d <= 0: return j+1
 *   A[j][j] = sqrt(d)
 *   for i in j+1 to n-1:
 *     s = sum_{k=0}^{j-1} A[i][k]*A[j][k]
 *     A[i][j] = (A[i][j] - s) / A[j][j]
 * return 0
 */

.globl cholesky
.text
.p2align 4
cholesky:
    testq   %rdi, %rdi
    jle     .Lreturn0

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r15
    movq    %rsi, %r14
    xorq    %rbx, %rbx

.Ljloop:
    cmpq    %r15, %rbx
    jge     .Lsuccess

    movq    %rbx, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %r12

    movsd   (%r12,%rbx,8), %xmm0

    xorq    %rcx, %rcx
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %ymm4, %ymm4, %ymm4

.Lsq_vec_loop:
    movq    %rbx, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Lsq_scalar_loop
    vmovupd (%r12,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm4, %ymm4
    addq    $4, %rcx
    jmp     .Lsq_vec_loop

.Lsq_scalar_loop:
    cmpq    %rbx, %rcx
    jge     .Lsq_reduce
    movsd   (%r12,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    incq    %rcx
    jmp     .Lsq_scalar_loop

.Lsq_reduce:
    vextractf128 $1, %ymm4, %xmm3
    vaddpd  %xmm3, %xmm4, %xmm4
    haddpd  %xmm4, %xmm4
    addsd   %xmm4, %xmm1

    subsd   %xmm1, %xmm0

    vxorpd  %xmm2, %xmm2, %xmm2
    comisd  %xmm2, %xmm0
    jbe     .Lfail

    sqrtsd  %xmm0, %xmm0
    movsd   %xmm0, (%r12,%rbx,8)

    leaq    1(%rbx), %rbp

.Liloop:
    cmpq    %r15, %rbp
    jge     .Lnext_j

    movq    %rbp, %rax
    imulq   %r15, %rax
    leaq    (%r14,%rax,8), %r13

    movsd   (%r13,%rbx,8), %xmm5

    xorq    %rcx, %rcx
    vxorpd  %xmm6, %xmm6, %xmm6
    vxorpd  %ymm7, %ymm7, %ymm7

.Ldot_vec_loop:
    movq    %rbx, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Ldot_scalar_loop
    vmovupd (%r13,%rcx,8), %ymm8
    vmovupd (%r12,%rcx,8), %ymm9
    vmulpd  %ymm9, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm7, %ymm7
    addq    $4, %rcx
    jmp     .Ldot_vec_loop

.Ldot_scalar_loop:
    cmpq    %rbx, %rcx
    jge     .Ldot_reduce
    movsd   (%r13,%rcx,8), %xmm8
    movsd   (%r12,%rcx,8), %xmm9
    mulsd   %xmm9, %xmm8
    addsd   %xmm8, %xmm6
    incq    %rcx
    jmp     .Ldot_scalar_loop

.Ldot_reduce:
    vextractf128 $1, %ymm7, %xmm9
    vaddpd  %xmm9, %xmm7, %xmm7
    haddpd  %xmm7, %xmm7
    addsd   %xmm7, %xmm6

    subsd   %xmm6, %xmm5
    divsd   %xmm0, %xmm5
    movsd   %xmm5, (%r13,%rbx,8)

    incq    %rbp
    jmp     .Liloop

.Lnext_j:
    incq    %rbx
    jmp     .Ljloop

.Lfail:
    leaq    1(%rbx), %rax
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lsuccess:
    xorq    %rax, %rax
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lreturn0:
    xorq    %rax, %rax
    ret
