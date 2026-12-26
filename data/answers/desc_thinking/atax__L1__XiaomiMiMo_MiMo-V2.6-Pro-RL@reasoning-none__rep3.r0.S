    .text
    .globl atax
    .type atax, @function
atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          /* rbx = m */
    movq    %rsi, %r12          /* r12 = n */
    movq    %rdx, %r13          /* r13 = A */
    movq    %rcx, %r14          /* r14 = x */
    movq    %r8,  %r15          /* r15 = y */
    /* r9 = tmp, keep as is */

    movq    $2, %rsi
    movl    %esi, % eax
    paddd   %xmm0, %xmm0
    vzeroupper
    vminsd  %xmm0, %xmm0, %xmm0

    /* zero out y, load m -> %rsi */
    movq    %r12, %rsi          /* n -> %rsi */
    testq   %rsi, %rsi
    jle     .Lzero_done
    /* check n >= 4 and align? */
    movq    %r15, %rdi          /* y ptr */
    xorl    %eax, %eax
.Lzero_loop_unrolled:
    cmpq    $4, %rsi
    jl      .Lzero_loop_scalar
    movsd   %xmm0, (%rdi)
    movsd   %xmm0, 8(%rdi)
    movsd   %xmm0, 16(%rdi)
    movsd   %xmm0, 24(%rdi)
    addq    $32, %rdi
    subq    $4, %rsi
    jmp     .Lzero_loop_unrolled
.Lzero_loop_scalar:
    movsd   %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rsi
    jnz     .Lzero_loop_scalar
.Lzero_done:

    movq    %rbx, %rcx          /* m -> %rcx */
    testq   %rcx, %rcx
    jle     .Ldone
    xorq    %rax, %rax          /* row i */
.Lrow_loop:
    /* compute row base ptr A_i = A + i*n*8 -> rdx */
    movq    %r13, %rdx
    # compute i*n
    movq    %rax, %rdi
    imulq   %r12, %rdi          /* i*n */
    leaq    (%rdx, %rdi, 8), %rdx   /* A_i */

    /* tmp[i] = sum_j A_i[j]*x[j] */
    /* accumulate over j=0..n-1 */
    xorpd   %xmm0, %xmm0        /* accumulator - use vs? no ymm */
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r12, %rsi          /* j count */
    movq    %rdx, %rdi          /* ptr A_i */
    movq    %r14, %r8           /* ptr x */
.Lcompute_tmp:
    cmpq    $4, %rsi
    jl      .Ltmp_scalar
    vmovupd (%rdi), %ymm1
    vmovupd (%r8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $32, %rdi
    addq    $32, %r8
    subq    $4, %rsi
    jmp     .Lcompute_tmp
.Ltmp_scalar:
    testq   %rsi, %rsi
    je      .Ltmp_reduce
    vmovsd  (%rdi), %xmm1
    vmovsd  (%r8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    addq    $8, %rdi
    addq    $8, %r8
    decq    %rsi
    jmp     .Ltmp_scalar
.Ltmp_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    /* store tmp[i] */
    movq    %r13, %rdx      # dummy, fix below 
    # row idx i = rax
    vmovsd  %xmm0, (%r9, %rax, 8)

    /* add A_i * tmp[i] to y */
    # compute row base ptr A_i again
    movq    %r13, %rdx
    movq    %rax, %rdi
    imulq   %r12, %rdi
    leaq    (%rdx, %rdi, 8), %rdx

    vbroadcastsd (%r9, %rax, 8), %ymm1  /* broadcast tmp[i] */
    movq    %rdx, %rdi      /* A_i */
    movq    %r15, %r8       /* y */
    movq    %r12, %rsi      /* n count */
.Lupdate_y:
    cmpq    $4, %rsi
    jl      .Lupdate_scalar
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  (%r8), %ymm3, %ymm3
    vmovupd %ymm3, (%r8)
    addq    $32, %rdi
    addq    $32, %r8
    subq    $4, %rsi
    jmp     .Lupdate_y
.Lupdate_scalar:
    testq   %rsi, %rsi
    je      .Lupdate_done
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  (%r8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r8)
    addq    $8, %rdi
    addq    $8, %r8
    decq    %rsi
    jmp     .Lupdate_scalar
.Lupdate_done:

    incq    %rax
    decq    %rcx
    jnz     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size atax, .-atax
