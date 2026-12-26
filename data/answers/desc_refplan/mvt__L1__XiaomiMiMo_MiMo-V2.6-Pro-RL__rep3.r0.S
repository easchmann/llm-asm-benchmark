        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        /* System V: rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A */

        movq    %rdi, %rax
        andq    $-4, %rax               /* rax = vector limit (n & ~3)      */
        xorl    %r10d, %r10d            /* i = 0                            */

.Lrow:
        cmpq    %rdi, %r10
        jge     .Ldone

        vxorpd  %ymm2, %ymm2, %ymm2     /* dot accumulator for x1[i]        */
        vbroadcastsd (%r8, %r10, 8), %ymm3   /* ymm3 = y_2[i] broadcast     */

        xorl    %r11d, %r11d            /* j = 0                            */
        cmpq    %rax, %r11
        jge     .Lscalar

        /* --- vector part: columns j .. j+3 of row i --- */
.Lvec:
        vmovupd (%r9, %r11, 8), %ymm4   /* A[i][j..j+3]                     */
        vmovupd (%rcx, %r11, 8), %ymm5  /* y_1[j..j+3]                      */
        vmulpd  %ymm4, %ymm5, %ymm5     /* A * y_1                          */
        vaddpd  %ymm5, %ymm2, %ymm2     /* dot += A * y_1                   */
        vmulpd  %ymm3, %ymm4, %ymm4     /* A * y_2[i]                       */
        vmovupd (%rdx, %r11, 8), %ymm5  /* x2[j..j+3]                       */
        vaddpd  %ymm4, %ymm5, %ymm5     /* x2 += A * y_2[i]                 */
        vmovupd %ymm5, (%rdx, %r11, 8)
        addq    $4, %r11
        cmpq    %rax, %r11
        jl      .Lvec

        /* horizontal reduction of the four dot-product lanes into xmm2[0] */
        vextractf128 $1, %ymm2, %xmm5   /* xmm5 = hi 128 bits               */
        vaddpd  %xmm5, %xmm2, %xmm2     /* [a+c, b+d]                       */
        vpermilpd $1, %xmm2, %xmm5      /* xmm5 = [b+d, a+c]                */
        vaddsd  %xmm5, %xmm2, %xmm2     /* xmm2 = (a+c)+(b+d)               */

        /* --- scalar tail: columns j .. n-1 --- */
.Lscalar:
        cmpq    %rdi, %r11
        jge     .Lrowdone
        vmovsd  (%r9, %r11, 8), %xmm4   /* A[i][j]                          */
        vmovsd  (%rcx, %r11, 8), %xmm5  /* y_1[j]                           */
        vmulsd  %xmm4, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm2, %xmm2     /* dot += A[i][j] * y_1[j]          */
        vmulsd  %xmm3, %xmm4, %xmm4     /* A[i][j] * y_2[i]                 */
        vaddsd  (%rdx, %r11, 8), %xmm4, %xmm5
        vmovsd  %xmm5, (%rdx, %r11, 8)  /* x2[j] += A[i][j] * y_2[i]        */
        incq    %r11
        jmp     .Lscalar

.Lrowdone:
        vaddsd  (%rsi, %r10, 8), %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi, %r10, 8)  /* x1[i] += dot product             */
        leaq    (%r9, %rdi, 8), %r9     /* A += 8*n bytes: next row         */
        incq    %r10
        jmp     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
