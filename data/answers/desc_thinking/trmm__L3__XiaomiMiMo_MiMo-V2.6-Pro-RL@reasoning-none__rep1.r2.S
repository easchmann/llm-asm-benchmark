// void trmm(long m, long n, double alpha, const double *A, double *B)
// B = alpha * A^T * B, A unit lower triangular (m x m), B is m x n.

.text
.globl trmm
.type trmm, @function

trmm:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $16, %rsp

    movq  %rdi, %r12
    movq  %rsi, %r13
    movq  %rdx, %r14
    movq  %rcx, %r15

    vmovsd  %xmm0, (%rsp)
    vbroadcastsd %xmm0, %ymm15

    testq %r12, %r12
    jle   .Lreturn
    testq %r13, %r13
    jle   .Lreturn

    xorq  %rbx, %rbx

.Lrow_loop:
    cmpq  %r12, %rbx
    jge   .Ltrmm_done

    movq  %rbx, %rax
    imulq %r13, %rax
    leaq  (%r15, %rax, 8), %r10

    leaq  (%r14, %rbx, 8), %r11

    movq  %r13, %r8
    shrq  $2, %r8
    xorq  %rcx, %rcx

.Lvec_j_loop:
    cmpq  %r8, %rcx
    jge   .Lscalar_tail_j

    vmovupd (%r10, %rcx, 8), %ymm0

    leaq  1(%rbx), %rdx

.Lvec_k_loop:
    cmpq  %r12, %rdx
    jge   .Lvec_k_end

    movq  %rdx, %rax
    imulq %r12, %rax
    vmovsd (%r11, %rax, 8), %xmm1
    vbroadcastsd %xmm1, %ymm2

    movq  %rdx, %rax
    imulq %r13, %rax
    addq  %rcx, %rax
    vmovupd (%r15, %rax, 8), %ymm3

    vfmadd231pd %ymm2, %ymm3, %ymm0

    incq  %rdx
    jmp   .Lvec_k_loop

.Lvec_k_end:
    vmulpd %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r10, %rcx, 8)
    addq  $4, %rcx
    jmp   .Lvec_j_loop

.Lscalar_tail_j:
    movq  %r13, %rcx
    shrq  $2, %rcx
    shlq  $2, %rcx

.Lscalar_j_loop:
    cmpq  %r13, %rcx
    jge   .Lnext_i

    vmovsd (%r10, %rcx, 8), %xmm0

    leaq  1(%rbx), %rdx

.Lscalar_k_loop:
    cmpq  %r12, %rdx
    jge   .Lscalar_k_end

    movq  %rdx, %rax
    imulq %r12, %rax
    vmovsd (%r11, %rax, 8), %xmm1

    movq  %rdx, %rax
    imulq %r13, %rax
    addq  %rcx, %rax
    vmovsd (%r15, %rax, 8), %xmm2

    vfmadd231sd %xmm1, %xmm2, %xmm0

    incq  %rdx
    jmp   .Lscalar_k_loop

.Lscalar_k_end:
    vmulsd (%rsp), %xmm0, %xmm0
    vmovsd %xmm0, (%r10, %rcx, 8)
    incq  %rcx
    jmp   .Lscalar_j_loop

.Lnext_i:
    incq  %rbx
    jmp   .Lrow_loop

.Ltrmm_done:
    vzeroupper

.Lreturn:
    addq  $16, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.size trmm, .-trmm
.section .note.GNU-stack,"",@progbits
