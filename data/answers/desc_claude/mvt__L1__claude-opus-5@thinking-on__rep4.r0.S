/* mvt: fused row-wise matrix-vector products
 *
 *   for i in 0..n-1:  x1[i] += sum_j A[i][j]*y_1[j]
 *   for i in 0..n-1:  x2[i] += sum_j A[j][i]*y_2[j]
 *
 * The second loop is restructured as a sequence of AXPY updates over rows:
 *   for i: for j: x2[j] += A[i][j]*y_2[i]
 * which lets both results be produced in a single pass over A.
 *
 * SysV args:
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 */

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12

    movq    %rdi, %rbx
    andq    $-8, %rbx
    shlq    $3, %rbx                  /* byte limit for 8-wide body   */
    movq    %rdi, %r12
    andq    $-4, %r12
    shlq    $3, %r12                  /* byte limit for 4-wide body   */
    movq    %rdi, %rax
    shlq    $3, %rax                  /* n*8 = row stride / full limit */

    xorl    %r10d, %r10d              /* i = 0 */

.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0       /* dot accumulator A */
    vxorpd  %ymm6, %ymm6, %ymm6       /* dot accumulator B */
    vbroadcastsd (%r8,%r10,8), %ymm1  /* y_2[i] broadcast  */
    xorl    %r11d, %r11d              /* j byte offset = 0 */

    cmpq    %rbx, %r11
    jae     .L4

.L8:
    vmovupd (%r9,%r11), %ymm2
    vmovupd 32(%r9,%r11), %ymm7

    vmulpd  (%rcx,%r11), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  32(%rcx,%r11), %ymm7, %ymm8
    vaddpd  %ymm8, %ymm6, %ymm6

    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  (%rdx,%r11), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11)
    vmulpd  %ymm1, %ymm7, %ymm5
    vaddpd  32(%rdx,%r11), %ymm5, %ymm5
    vmovupd %ymm5, 32(%rdx,%r11)

    addq    $64, %r11
    cmpq    %rbx, %r11
    jb      .L8

.L4:
    vaddpd  %ymm6, %ymm0, %ymm0
    cmpq    %r12, %r11
    jae     .Lhsum

    /* at most one 4-wide block remains */
    vmovupd (%r9,%r11), %ymm2
    vmulpd  (%rcx,%r11), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  (%rdx,%r11), %ymm4, %ymm4
    vmovupd %ymm4, (%rdx,%r11)
    addq    $32, %r11

.Lhsum:
    vextractf128 $1, %ymm0, %xmm5
    vaddpd  %xmm5, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

.Ltl:
    cmpq    %rax, %r11
    jae     .Ltlend
    vmovsd  (%r9,%r11), %xmm2
    vmulsd  (%rcx,%r11), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  (%rdx,%r11), %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%r11)
    addq    $8, %r11
    jmp     .Ltl

.Ltlend:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)

    addq    %rax, %r9                 /* advance to next row of A */
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

    popq    %r12
    popq    %rbx

.Ldone:
    vzeroupper
    ret
    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
