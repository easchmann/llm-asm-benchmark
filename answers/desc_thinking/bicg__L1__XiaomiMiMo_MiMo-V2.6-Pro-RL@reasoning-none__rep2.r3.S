    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    /* rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 16(%rbp)=r */
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8,  %rbx
    movq    %r9,  %rsi
    movq    16(%rbp), %r8

    /* zero s */
    movq    %r15, %rdi
    movq    %r12, %rcx
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %xmm1, %xmm1, %xmm1
.zero_vec:
    cmpq    $4, %rcx
    jb      .zero_sse
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     .zero_vec
.zero_sse:
    cmpq    $2, %rcx
    jb      .zero_one
    movupd  %xmm1, (%rdi)
    addq    $16, %rdi
    subq    $2, %rcx
.zero_one:
    cmpq    $1, %rcx
    jb      .zero_done
    movsd   %xmm1, (%rdi)
.zero_done:

.row_loop:
    testq   %r13, %r13
    jz      .done

    /* q[i] = dot(row, p) */
    movq    %r14, %rdi
    movq    %rsi, %r10
    movq    %r12, %rcx
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1

.dot_vec:
    cmpq    $8, %rcx
    jb      .dot_vec_rest
    vmovupd (%rdi), %ymm2
    vmovupd (%r10), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd 32(%rdi), %ymm2
    vmovupd 32(%r10), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $64, %rdi
    addq    $64, %r10
    subq    $8, %rcx
    jmp     .dot_vec

.dot_vec_rest:
    cmpq    $4, %rcx
    jb      .dot_sse
    vmovupd (%rdi), %ymm2
    vmovupd (%r10), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rdi
    addq    $32, %r10
    subq    $4, %rcx

.dot_sse:
    cmpq    $2, %rcx
    jb      .dot_one
    vmovupd (%rdi), %xmm4
    vmovupd (%r10), %xmm5
    vmulpd  %xmm4, %xmm5, %xmm6
    vaddpd  %xmm6, %xmm0, %xmm0
    addq    $16, %rdi
    addq    $16, %r10
    subq    $2, %rcx

.dot_one:
    cmpq    $1, %rcx
    jb      .dot_sum
    vmovsd  (%rdi), %xmm4
    vmovsd  (%r10), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm6
    vaddsd  %xmm6, %xmm0, %xmm0

.dot_sum:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $0, %ymm0, %xmm2
    vextractf128 $1, %ymm0, %xmm3
    addpd   %xmm3, %xmm2
    movhlps %xmm2, %xmm3
    addpd   %xmm3, %xmm2
    haddpd  %xmm2, %xmm2
    movsd   %xmm2, (%rbx)
    addq    $8, %rbx

    /* s += r[i]*row */
    vbroadcastsd (%r8), %ymm7
    movsd   %xmm7, %xmm8
    movq    %r15, %rdi
    movq    %r14, %rdx
    movq    %r12, %rcx

.axpy_vec:
    cmpq    $8, %rcx
    jb      .axpy_vec_rest
    vmovupd (%rdi), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm1, %ymm7, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    vmovupd 32(%rdi), %ymm0
    vmovupd 32(%rdx), %ymm1
    vmulpd  %ymm1, %ymm7, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, 32(%rdi)
    addq    $64, %rdi
    addq    $64, %rdx
    subq    $8, %rcx
    jmp     .axpy_vec

.axpy_vec_rest:
    cmpq    $4, %rcx
    jb      .axpy_sse
    vmovupd (%rdi), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm1, %ymm7, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    addq    $32, %rdx
    subq    $4, %rcx

.axpy_sse:
    cmpq    $2, %rcx
    jb      .axpy_one
    vmovupd (%rdi), %xmm0
    vmovupd (%rdx), %xmm1
    vmulpd  %xmm1, %xmm8, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vmovupd %xmm0, (%rdi)
    addq    $16, %rdi
    addq    $16, %rdx
    subq    $2, %rcx

.axpy_one:
    cmpq    $1, %rcx
    jb      .row_step
    vmovsd  (%rdi), %xmm0
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm1, %xmm8, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)

.row_step:
    movq    %r12, %rax
    shlq    $3, %rax
    addq    %rax, %r14
    addq    $8, %r8
    subq    $1, %r13
    jmp     .row_loop

.done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
