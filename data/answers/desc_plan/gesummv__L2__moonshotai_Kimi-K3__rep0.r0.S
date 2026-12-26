/* gesummv: y = alpha*A*x + beta*B*x
 *
 *   rdi = n
 *   rsi = A (n x n, row-major)
 *   rdx = B (n x n, row-major)
 *   rcx = tmp (n)
 *   r8  = x  (n)
 *   r9  = y  (n)
 *   xmm0 = alpha
 *   xmm1 = beta
 */
    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    movq    %rdi, %r11
    andq    $-4, %r11                 /* r11 = n & ~3 : vector-loop element bound */
    xorq    %r10, %r10                /* i = 0 */
    testq   %rdi, %rdi
    jle     .Ldone                    /* n >= 1 is guaranteed; pre-test is free */

.Lrow:
    vxorpd  %ymm4, %ymm4, %ymm4       /* sumA accumulator */
    vxorpd  %ymm5, %ymm5, %ymm5       /* sumB accumulator */
    xorq    %rax, %rax                /* j = 0 */

    /* 4-wide vector loop over j */
.Lvec:
    cmpq    %r11, %rax
    jae     .Lvec_done
    vmovupd (%r8,%rax,8), %ymm3       /* x[j..j+3] */
    vmovupd (%rsi,%rax,8), %ymm6      /* A[i][j..j+3] */
    vmulpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd (%rdx,%rax,8), %ymm7      /* B[i][j..j+3] */
    vmulpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    addq    $4, %rax
    jmp     .Lvec

.Lvec_done:
    /* horizontal sum of ymm4 -> low 64 bits of xmm4 */
    vextractf128 $1, %ymm4, %xmm2
    vaddpd  %xmm2, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm2
    vaddsd  %xmm2, %xmm4, %xmm4       /* xmm4[63:0] = sumA (vector part) */
    /* horizontal sum of ymm5 -> low 64 bits of xmm5 */
    vextractf128 $1, %ymm5, %xmm2
    vaddpd  %xmm2, %xmm5, %xmm5
    vunpckhpd %xmm5, %xmm5, %xmm2
    vaddsd  %xmm2, %xmm5, %xmm5       /* xmm5[63:0] = sumB (vector part) */

    /* scalar remainder loop for j = r11 .. n-1 (rax continues, no reset) */
.Lrem:
    cmpq    %rdi, %rax
    jae     .Lrem_done
    vmovsd  (%r8,%rax,8), %xmm2       /* x[j] */
    vmovsd  (%rsi,%rax,8), %xmm6      /* A[i][j] */
    vmulsd  %xmm2, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  (%rdx,%rax,8), %xmm7      /* B[i][j] */
    vmulsd  %xmm2, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm5, %xmm5
    addq    $1, %rax
    jmp     .Lrem

.Lrem_done:
    vmovsd  %xmm4, (%rcx,%r10,8)      /* tmp[i] = sumA */
    vmulsd  %xmm0, %xmm4, %xmm6       /* alpha * sumA */
    vmulsd  %xmm1, %xmm5, %xmm7       /* beta  * sumB */
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  %xmm6, (%r9,%r10,8)       /* y[i] = alpha*sumA + beta*sumB */

    leaq    (%rsi,%rdi,8), %rsi       /* A row += row stride 8*n */
    leaq    (%rdx,%rdi,8), %rdx       /* B row += row stride 8*n */
    addq    $1, %r10
    cmpq    %rdi, %r10
    jb      .Lrow

.Ldone:
    vzeroupper
    ret
    .size   gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
