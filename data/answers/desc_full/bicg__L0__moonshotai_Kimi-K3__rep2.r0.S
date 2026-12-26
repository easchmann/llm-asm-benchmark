    .text
    .globl  bicg
    .type   bicg, @function
bicg:
    /* System V AMD64 arguments:
       rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r */
    movq    8(%rsp), %r10           /* r10 = r (load before pushing) */
    pushq   %rbx
    movq    %rdi, %rbx
    andq    $-4, %rbx               /* rbx = m & ~3 (vector loop bound) */

    /* s[j] = 0.0 for j in [0, m) */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax              /* j = 0 */
.Lzero_vec:
    cmpq    %rbx, %rax
    jae     .Lzero_tail
    vmovupd %ymm0, (%rcx,%rax,8)
    addq    $4, %rax
    jmp     .Lzero_vec
.Lzero_tail:
    cmpq    %rdi, %rax
    jae     .Lzero_done
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lzero_tail
.Lzero_done:

    xorl    %r11d, %r11d            /* i = 0 */
.Louter:
    cmpq    %rsi, %r11
    jae     .Ldone

    vbroadcastsd (%r10,%r11,8), %ymm4   /* ymm4 = r[i] in all 4 lanes */
    vxorpd  %ymm5, %ymm5, %ymm5         /* vector accumulator for q[i] */
    xorl    %eax, %eax                  /* j = 0 */

.Linner_vec:
    cmpq    %rbx, %rax
    jae     .Linner_reduce
    vmovupd (%rdx,%rax,8), %ymm0        /* A[i][j..j+3] */
    vmulpd  %ymm4, %ymm0, %ymm1         /* r[i] * A[i][j..j+3] */
    vaddpd  (%rcx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rax,8)        /* s[j] += r[i]*A[i][j] */
    vmulpd  (%r9,%rax,8), %ymm0, %ymm0  /* A[i][j] * p[j] */
    vaddpd  %ymm0, %ymm5, %ymm5         /* q[i] partial sums */
    addq    $4, %rax
    jmp     .Linner_vec

.Linner_reduce:
    /* horizontal sum of ymm5 into low lane of xmm5 */
    vextractf128 $1, %ymm5, %xmm2
    vaddpd  %xmm2, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5

.Linner_tail:
    cmpq    %rdi, %rax
    jae     .Lstore_q
    vmovsd  (%rdx,%rax,8), %xmm0        /* A[i][j] */
    vmulsd  %xmm4, %xmm0, %xmm1         /* r[i] * A[i][j] */
    vaddsd  (%rcx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rax,8)        /* s[j] += r[i]*A[i][j] */
    vmulsd  (%r9,%rax,8), %xmm0, %xmm0  /* A[i][j] * p[j] */
    vaddsd  %xmm0, %xmm5, %xmm5         /* q[i] += ... */
    incq    %rax
    jmp     .Linner_tail

.Lstore_q:
    vmovsd  %xmm5, (%r8,%r11,8)         /* q[i] = accumulated sum */
    leaq    (%rdx,%rdi,8), %rdx         /* advance A by one row (m doubles) */
    incq    %r11
    jmp     .Louter

.Ldone:
    popq    %rbx
    vzeroupper
    ret
    .size   bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
