/* gemver: x86-64 AT&T syntax, SSE2/AVX/AVX2 only (no AVX-512) */

    .text
    .globl gemver
    .type gemver, @function

/* Arguments:
 *   rdi = n
 *   xmm0 = alpha
 *   xmm1 = beta
 *   rsi = A
 *   rdx = u1
 *   rcx = v1
 *   r8  = u2
 *   r9  = v2
 *   16(rbp) = w
 *   24(rbp) = x
 *   32(rbp) = y
 *   40(rbp) = z
 *
 * Local frame (below the 5 pushed callee-saved regs):
 *   -48(rbp)  alpha
 *   -56(rbp)  beta
 *   -64(rbp)  w
 *   -72(rbp)  x
 *   -80(rbp)  y
 *   -88(rbp)  z
 */

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx                    /* -8(%rbp)  */
    push    %r12                    /* -16(%rbp) */
    push    %r13                    /* -24(%rbp) */
    push    %r14                    /* -32(%rbp) */
    push    %r15                    /* -40(%rbp) */
    sub     $64, %rsp               /* locals: -48(%rbp) .. -104(%rbp) */

    /* stash scalars */
    vmovsd  %xmm0, -48(%rbp)        /* alpha */
    vmovsd  %xmm1, -56(%rbp)        /* beta  */

    /* load stack args and stash them */
    mov     16(%rbp), %r10          /* w */
    mov     24(%rbp), %r11          /* x */
    mov     32(%rbp), %rax          /* y */
    mov     40(%rbp), %r13          /* z */

    mov     %r10, -64(%rbp)         /* w */
    mov     %r11, -72(%rbp)         /* x */
    mov     %rax, -80(%rbp)         /* y */
    mov     %r13, -88(%rbp)         /* z */

    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdi, %r15
    and     $-4, %r15               /* vectorized length */

    /* ---------------------------------------------------------------- */
    /* Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]                    */
    /* ---------------------------------------------------------------- */
    xor     %rax, %rax              /* i = 0 */
    mov     %rsi, %r14              /* row pointer = A */
.Lp1_i:
    vbroadcastsd (%rdx,%rax,8), %ymm2    /* u1[i] */
    vbroadcastsd (%r8,%rax,8), %ymm3     /* u2[i] */

    xor     %rbx, %rbx              /* j = 0 */
    test    %r15, %r15
    jle     .Lp1_j_tail
.Lp1_j4:
    vmovupd (%rcx,%rbx,8), %ymm4         /* v1[j..j+3] */
    vmovupd (%r9,%rbx,8), %ymm5          /* v2[j..j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd (%r14,%rbx,8), %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%r14,%rbx,8)
    add     $4, %rbx
    cmp     %r15, %rbx
    jl      .Lp1_j4
.Lp1_j_tail:
    cmp     %rdi, %rbx
    jge     .Lp1_j_done
.Lp1_j1:
    vmovsd  (%rcx,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r9,%rbx,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%r14,%rbx,8), %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, (%r14,%rbx,8)
    add     $1, %rbx
    cmp     %rdi, %rbx
    jl      .Lp1_j1
.Lp1_j_done:
    lea     (%r14,%rdi,8), %r14     /* next row */
    add     $1, %rax
    cmp     %rdi, %rax
    jl      .Lp1_i

    /* ---------------------------------------------------------------- */
    /* Phase 2: x[i] += beta * sum_j A[j][i]*y[j];  then x[i] += z[i]   */
    /* Column-wise: for each row j, x[] += (beta*y[j]) * A[j][*]        */
    /* ---------------------------------------------------------------- */
    mov     -72(%rbp), %r11         /* x */
    mov     -80(%rbp), %r12         /* y */
    mov     -88(%rbp), %r13         /* z */

    xor     %rax, %rax              /* j = 0 */
    mov     %rsi, %r14              /* row pointer */

    vbroadcastsd -56(%rbp), %ymm7   /* beta */
.Lp2_j:
    vbroadcastsd (%r12,%rax,8), %ymm2    /* y[j] */
    vmulpd  %ymm7, %ymm2, %ymm2          /* beta*y[j] */

    xor     %rbx, %rbx
    test    %r15, %r15
    jle     .Lp2_i_tail
.Lp2_i4:
    vmovupd (%r14,%rbx,8), %ymm4         /* A[j][i..i+3] */
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd (%r11,%rbx,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rbx,8)
    add     $4, %rbx
    cmp     %r15, %rbx
    jl      .Lp2_i4
.Lp2_i_tail:
    cmp     %rdi, %rbx
    jge     .Lp2_i_done
.Lp2_i1:
    vmovsd  (%r14,%rbx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r11,%rbx,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%rbx,8)
    add     $1, %rbx
    cmp     %rdi, %rbx
    jl      .Lp2_i1
.Lp2_i_done:
    lea     (%r14,%rdi,8), %r14
    add     $1, %rax
    cmp     %rdi, %rax
    jl      .Lp2_j

    /* x[i] += z[i] */
    xor     %rbx, %rbx
    test    %r15, %r15
    jle     .Lp2z_tail
.Lp2z_4:
    vmovupd (%r11,%rbx,8), %ymm4
    vmovupd (%r13,%rbx,8), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rbx,8)
    add     $4, %rbx
    cmp     %r15, %rbx
    jl      .Lp2z_4
.Lp2z_tail:
    cmp     %rdi, %rbx
    jge     .Lp2z_done
.Lp2z_1:
    vmovsd  (%r11,%rbx,8), %xmm4
    vmovsd  (%r13,%rbx,8), %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rbx,8)
    add     $1, %rbx
    cmp     %rdi, %rbx
    jl      .Lp2z_1
.Lp2z_done:

    /* ---------------------------------------------------------------- */
    /* Phase 3: w[i] += alpha * sum_j A[i][j]*x[j]                      */
    /* ---------------------------------------------------------------- */
    mov     -64(%rbp), %r10         /* w */
    mov     -72(%rbp), %r11         /* x */

    xor     %rax, %rax              /* i = 0 */
    mov     %rsi, %r14              /* row pointer */
.Lp3_i:
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1

    xor     %rbx, %rbx
    test    %r15, %r15
    jle     .Lp3_j_tail
.Lp3_j4:
    vmovupd (%r14,%rbx,8), %ymm4
    vmovupd (%r11,%rbx,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $4, %rbx
    cmp     %r15, %rbx
    jl      .Lp3_j4
.Lp3_j_tail:
    cmp     %rdi, %rbx
    jge     .Lp3_j_done
.Lp3_j1:
    vmovsd  (%r14,%rbx,8), %xmm4
    vmovsd  (%r11,%rbx,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    add     $1, %rbx
    cmp     %rdi, %rbx
    jl      .Lp3_j1
.Lp3_j_done:
    /* horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0

    /* w[i] += alpha * acc */
    vmovsd  -48(%rbp), %xmm2
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%r10,%rax,8), %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%rax,8)

    lea     (%r14,%rdi,8), %r14
    add     $1, %rax
    cmp     %rdi, %rax
    jl      .Lp3_i

.Ldone:
    vzeroupper
    add     $64, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
