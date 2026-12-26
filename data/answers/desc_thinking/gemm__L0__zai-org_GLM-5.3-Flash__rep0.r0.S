# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
    .text
    .globl gemm
    .type  gemm, @function
gemm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $40, %rsp

    movsd %xmm0, (%rsp)          # alpha
    movsd %xmm1, 8(%rsp)         # beta
    movq  %rdx, 16(%rsp)         # nk

    movq  %rsi, %r13             # nj
    movq  %r9,  %r14             # B base
    movq  %rcx, %rbx             # C current row base
    movq  %r8,  %rbp             # A current row base
    movq  %rdi, %r15             # ni counter

.Li_loop:
    # scale C row by beta
    vbroadcastsd 8(%rsp), %ymm0
    movq  %rbx, %rax
    movq  %r13, %rcx
    cmpq  $4, %rcx
    jl    .Lscale_tail
.Lscale_vec:
    vmovupd (%rax), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    addq  $32, %rax
    subq  $4, %rcx
    cmpq  $4, %rcx
    jge   .Lscale_vec
.Lscale_tail:
    testq %rcx, %rcx
    jz    .Lk_init
.Lscale_tail_loop:
    vmovsd (%rax), %xmm1
    vmulsd 8(%rsp), %xmm1, %xmm1
    vmovsd %xmm1, (%rax)
    addq  $8, %rax
    decq  %rcx
    jnz   .Lscale_tail_loop

.Lk_init:
    movq  16(%rsp), %r12         # k counter
    vbroadcastsd (%rsp), %ymm0   # alpha
    movq  %r14, %rsi             # B row pointer

.Lk_loop:
    vbroadcastsd (%rbp), %ymm3   # A[i][k]
    vmulpd  %ymm0, %ymm3, %ymm3

    movq  %rbx, %rax
    movq  %rsi, %r9
    movq  %r13, %rcx
    cmpq  $4, %rcx
    jl    .Lj_tail
.Lj_vec:
    vmulpd  (%r9), %ymm3, %ymm1
    vmovupd (%rax), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rax)
    addq  $32, %rax
    addq  $32, %r9
    subq  $4, %rcx
    cmpq  $4, %rcx
    jge   .Lj_vec
.Lj_tail:
    testq %rcx, %rcx
    jz    .Lk_next
.Lj_tail_loop:
    vmovsd (%r9), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vmovsd (%rax), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rax)
    addq  $8, %rax
    addq  $8, %r9
    decq  %rcx
    jnz   .Lj_tail_loop

.Lk_next:
    addq  %r13, %rsi             # next B row
    incq  %rbp                   # next A[i][k]
    decq  %r12
    jnz   .Lk_loop

    addq  %r13, %rbx             # next C row (rbp already advanced nk elements)
    decq  %r15
    jnz   .Li_loop

    vzeroupper
    addq  $40, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret
