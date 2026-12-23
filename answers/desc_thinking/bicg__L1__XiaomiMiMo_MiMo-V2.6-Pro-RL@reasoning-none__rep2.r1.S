    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          /* r12 = m */
    movq    %rsi, %r13          /* r13 = n */
    movq    %rdx, %r14          /* r14 = A row ptr */
    movq    %rcx, %r15          /* r15 = s base */
    movq    %r8,  %rbx          /* rbx = q ptr (advanced) */
    movq    %r9,  %rsi          /* rsi = p base */
    movq    16(%rbp), %r8       /* r8 = r ptr (advanced) */

    /* s[0..m-1] = 0 */
    movq    %r15, %rdi
    movq    %r12, %rcx
    vpxor   %ymm0, %ymm0, %ymm0
.zero_loop:
    cmpq    $4, %rcx
    jb      .zero_scalar_loop
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     .zero_loop
.zero_scalar_loop:
    cmpq    $2, %rcx
    jb      .zero_r1
    xorpd   %xmm1, %xmm1
    movupd  %xmm1, (%rdi)
    addq    $16, %rdi
    subq    $2, %rcx
.zero_r1:
    cmpq    $1, %rcx
    jb      .zero_done
    xorpd   %xmm1, %xmm1
    movsd   %xmm1, (%rdi)
    subq    $1, %rcx
.zero_done:

    /* Main loop */
.row_loop:
    testq   %r13, %r13
    jz      .done

    /* Dot product: q[i] = sum_j A[i][j] * p[j] */
    movq    %r14, %rdi          /* read-only copy A row */
    movq    %rsi, %r10          /* read-only copy p */
    movq    %r12, %rcx          /* m remaining */
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1

.dot_vec_loop:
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
    jmp     .dot_vec_loop

.dot_vec_rest:
    cmpq    $4, %rcx
    jb      .dot_sse_rest
    vmovupd (%rdi), %ymm2
    vmovupd (%r10), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rdi
    addq    $32, %r10
    subq    $4, %rcx
    jmp     .dot_vec_rest

.dot_sse_rest:
    cmpq    $2, %rcx
    jb      .dot_scalar_rest
    movupd  (%rdi), %xmm2
    movupd  (%r10), %xmm3
    mulpd   %xmm2, %xmm3
    vextractf128 $0, %ymm0, %xmm4
    addpd   %xmm3, %xmm4
    vinsertf128 $0, %xmm4, %ymm0, %ymm0
    addq    $16, %rdi
    addq    $16, %r10
    subq    $2, %rcx

.dot_scalar_rest:
    cmpq    $1, %rcx
    jb      .dot_sum
    movsd   (%rdi), %xmm2
    movsd   (%r10), %xmm3
    mulsd   %xmm2, %xmm3
    vextractf128 $0, %ymm0, %xmm4
    addsd   %xmm3, %xmm4
    vinsertf128 $0, %xmm4, %ymm0, %ymm0
    subq    $1, %rcx

.dot_sum:
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $0, %ymm0, %xmm2
    vextractf128 $1, %ymm0, %xmm3
    addpd   %xmm3, %xmm2
    movhlps %xmm2, %xmm3
    addpd   %xmm3, %xmm2
    haddpd  %xmm2, %xmm2

    movsd   %xmm2, (%rbx)      /* q[i] */
    addq    $8, %rbx

    /* S accumulation: s[j] += r[i] * A[i][j] */
    vbroadcastsd (%r8), %ymm7   /* ymm7 = r[i] */

    movq    %r15, %rdi          /* s ptr */
    movq    %r14, %rdx          /* A row ptr */
    movq    %r12, %rcx          /* m remaining */

.axpy_vec_loop:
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
    jmp     .axpy_vec_loop

.axpy_vec_rest:
    cmpq    $4, %rcx
    jb      .axpy_sse_rest
    vmovupd (%rdi), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm1, %ymm7, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .axpy_vec_rest

.axpy_sse_rest:
    cmpq    $2, %rcx
    jb      .axpy_scalar_rest
    /* Use full-width ymm ops to avoid illegal instruction; we have 2 remaining but
       we can safely process 2 with SSE only if we don't fault. Safer: scalar. */
    movsd   (%rdi), %xmm0
    movsd   (%rdx), %xmm1
    movsd   (%r8),  %xmm7s      /* not needed; use ymm7 lower half */
    /* Use lower half of ymm7 to multiply */
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    addq    $8, %rdx
    subq    $1, %rcx
    /* second one */
    movsd   (%rdi), %xmm0
    movsd   (%rdx), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    addq    $8, %rdx
    subq    $1, %rcx

.axpy_scalar_rest:
    cmpq    $1, %rcx
    jb      .row_step_end
    movsd   (%rdi), %xmm0
    movsd   (%rdx), %xmm1
    mulsd   %xmm7, %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%rdi)
    subq    $1, %rcx

.row_step_end:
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
