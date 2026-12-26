/* mvt: x1[i] += sum_j A[i*n+j]*y_1[j];  x2[i] += sum_j A[j*n+i]*y_2[j] */
    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    /* System V: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A */
    movq    %rdi, %rax
    andq    $-4, %rax              /* rax = n & -4 : end of vector part */
    xorl    %r10d, %r10d           /* i = 0 */

.Lrow_loop:
    cmpq    %rdi, %r10
    jge     .Ldone

    vxorpd  %ymm2, %ymm2, %ymm2    /* accumulator for the row dot product */
    vbroadcastsd (%r8,%r10,8), %ymm3   /* ymm3 = y_2[i] broadcast */

    xorl    %r11d, %r11d           /* j = 0 */

.Lvec_loop:
    cmpq    %rax, %r11
    jge     .Lreduce
    vmovupd (%r9,%r11,8), %ymm4            /* A[i][j..j+3]             */
    vmulpd  (%rcx,%r11,8), %ymm4, %ymm5    /* A[i][j..j+3]*y_1[j..j+3] */
    vaddpd  %ymm5, %ymm2, %ymm2            /* accumulate dot product   */
    vmulpd  %ymm3, %ymm4, %ymm5            /* A[i][j..j+3]*y_2[i]      */
    vaddpd  (%rdx,%r11,8), %ymm5, %ymm5    /* + x2[j..j+3]             */
    vmovupd %ymm5, (%rdx,%r11,8)           /* store back               */
    addq    $4, %r11
    jmp     .Lvec_loop

.Lreduce:
    /* horizontal sum of ymm2 into xmm2[0] */
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

.Lscalar_loop:
    cmpq    %rdi, %r11
    jge     .Lstore
    vmovsd  (%r9,%r11,8), %xmm4        /* a = A[i][j]                */
    vmovsd  (%rcx,%r11,8), %xmm5       /* y_1[j]                     */
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2        /* sum += a*y_1[j]            */
    vmulsd  %xmm3, %xmm4, %xmm5        /* a * y_2[i] (xmm3[0])       */
    vmovsd  (%rdx,%r11,8), %xmm7
    vaddsd  %xmm5, %xmm7, %xmm7
    vmovsd  %xmm7, (%rdx,%r11,8)       /* x2[j] += a*y_2[i]          */
    addq    $1, %r11
    jmp     .Lscalar_loop

.Lstore:
    vmovsd  (%rsi,%r10,8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%r10,8)       /* x1[i] += sum               */

    leaq    (%r9,%rdi,8), %r9          /* advance to next row of A   */
    incq    %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size   mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
