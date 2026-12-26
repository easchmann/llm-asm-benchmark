/* mvt: x1 += A*y_1 ; x2 += A^T*y_2
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * SysV x86-64:  rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
 *
 * Single fused pass over A (row-major):
 *   for i:
 *       s = 0
 *       for j: s      += A[i][j]*y_1[j]
 *              x2[j]  += A[i][j]*y_2[i]
 *       x1[i] += s
 *
 * Uses AVX (no AVX-512, no FMA).
 */

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        testq   %rdi, %rdi
        jle     .Lret

        pushq   %rbx
        pushq   %r12
        pushq   %r13

        movq    %rdi, %r11
        shlq    $3, %r11                /* r11 = n*8  (row size in bytes)   */

        movq    %r11, %rax
        imulq   %rdi, %rax              /* rax = n*n*8                      */
        leaq    (%r9,%rax), %rbx        /* rbx = A + n*n*8  (end of matrix)  */

        movq    %r11, %r12
        subq    $64, %r12               /* r12 = n*8 - 64 (limit, 8-wide)    */
        movq    %r11, %r13
        subq    $32, %r13               /* r13 = n*8 - 32 (limit, 4-wide)    */

        movq    %r9, %r10               /* r10 = current row pointer         */

        .p2align 4
.Louter:
        vbroadcastsd (%r8), %ymm15      /* ymm15 = y_2[i] (all lanes)        */
        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm1, %xmm1, %xmm1
        xorl    %eax, %eax              /* rax = byte offset j*8             */

        cmpq    %r12, %rax
        jg      .Lchk4

        .p2align 4
.Lloop8:
        vmovupd (%r10,%rax), %ymm4
        vmovupd 32(%r10,%rax), %ymm5

        vmulpd  (%rcx,%rax), %ymm4, %ymm6
        vmulpd  32(%rcx,%rax), %ymm5, %ymm7
        vaddpd  %ymm6, %ymm0, %ymm0
        vaddpd  %ymm7, %ymm1, %ymm1

        vmulpd  %ymm15, %ymm4, %ymm8
        vmulpd  %ymm15, %ymm5, %ymm9
        vaddpd  (%rdx,%rax), %ymm8, %ymm8
        vaddpd  32(%rdx,%rax), %ymm9, %ymm9
        vmovupd %ymm8, (%rdx,%rax)
        vmovupd %ymm9, 32(%rdx,%rax)

        addq    $64, %rax
        cmpq    %r12, %rax
        jle     .Lloop8

.Lchk4:
        cmpq    %r13, %rax
        jg      .Lhsum

        .p2align 4
.Lloop4:
        vmovupd (%r10,%rax), %ymm4

        vmulpd  (%rcx,%rax), %ymm4, %ymm6
        vaddpd  %ymm6, %ymm0, %ymm0

        vmulpd  %ymm15, %ymm4, %ymm8
        vaddpd  (%rdx,%rax), %ymm8, %ymm8
        vmovupd %ymm8, (%rdx,%rax)

        addq    $32, %rax
        cmpq    %r13, %rax
        jle     .Lloop4

.Lhsum:
        /* horizontal sum of ymm0 + ymm1 -> xmm0 (scalar) */
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        /* scalar tail */
        .p2align 4
.Lloop1:
        cmpq    %r11, %rax
        jge     .Lrowdone

        vmovsd  (%r10,%rax), %xmm4
        vmulsd  (%rcx,%rax), %xmm4, %xmm6
        vaddsd  %xmm6, %xmm0, %xmm0

        vmulsd  %xmm15, %xmm4, %xmm8
        vaddsd  (%rdx,%rax), %xmm8, %xmm8
        vmovsd  %xmm8, (%rdx,%rax)

        addq    $8, %rax
        jmp     .Lloop1

.Lrowdone:
        vaddsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)

        addq    $8, %rsi                /* ++x1                             */
        addq    $8, %r8                 /* ++y_2                            */
        addq    %r11, %r10              /* next row                         */
        cmpq    %rbx, %r10
        jb      .Louter

        vzeroupper
        popq    %r13
        popq    %r12
        popq    %rbx
.Lret:
        ret
        .size   mvt, .-mvt
        .section .note.GNU-stack,"",@progbits
