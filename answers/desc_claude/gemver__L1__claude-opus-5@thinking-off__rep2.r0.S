/* gemver - x86-64 AT&T syntax, AVX/AVX2 (no AVX-512, no FMA) */

    .text
    .globl gemver
    .type gemver, @function

/* Arguments:
     rdi = n
     xmm0 = alpha
     xmm1 = beta
     rsi = A
     rdx = u1
     rcx = v1
     r8  = u2
     r9  = v2
     8(rsp)  = w
     16(rsp) = x
     24(rsp) = y
     32(rsp) = z
*/

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $64, %rsp

    /* save scalars */
    vmovsd  %xmm0, -8(%rbp)         /* alpha */
    vmovsd  %xmm1, -16(%rbp)        /* beta  */

    mov     16(%rbp), %r10          /* w */
    mov     24(%rbp), %r11          /* x */
    mov     32(%rbp), %rbx          /* y */
    mov     40(%rbp), %r12          /* z */

    mov     %r10, -32(%rbp)         /* w */
    mov     %r11, -40(%rbp)         /* x */
    mov     %rbx, -48(%rbp)         /* y */
    mov     %r12, -56(%rbp)         /* z */

    test    %rdi, %rdi
    jle     .Ldone

    /* ---------------------------------------------------------------
       Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
       --------------------------------------------------------------- */
    xor     %r13, %r13              /* i = 0 */
    mov     %rsi, %r14              /* row pointer = A */
.Lp1_row:
    /* broadcast u1[i], u2[i] */
    vbroadcastsd (%rdx,%r13,8), %ymm0    /* u1[i] */
    vbroadcastsd (%r8,%r13,8), %ymm1     /* u2[i] */

    xor     %rax, %rax              /* j = 0 */
    mov     %rdi, %r15
    and     $-4, %r15               /* n rounded down to multiple of 4 */
    cmp     $0, %r15
    je      .Lp1_tail

.Lp1_vec:
    vmovupd (%rcx,%rax,8), %ymm2    /* v1[j..j+3] */
    vmovupd (%r9,%rax,8), %ymm3     /* v2[j..j+3] */
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd (%r14,%rax,8), %ymm4    /* A[i][j..j+3] */
    vaddpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    add     $4, %rax
    cmp     %r15, %rax
    jb      .Lp1_vec

.Lp1_tail:
    cmp     %rdi, %rax
    jge     .Lp1_next
.Lp1_tail_loop:
    vmovsd  (%rcx,%rax,8), %xmm2
    vmovsd  (%r9,%rax,8), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  (%r14,%rax,8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    inc     %rax
    cmp     %rdi, %rax
    jb      .Lp1_tail_loop

.Lp1_next:
    lea     (%r14,%rdi,8), %r14     /* next row */
    inc     %r13
    cmp     %rdi, %r13
    jb      .Lp1_row

    /* ---------------------------------------------------------------
       Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
       Column-oriented: accumulate rows scaled by beta*y[j] into x.
       --------------------------------------------------------------- */
    mov     -40(%rbp), %r11         /* x */
    mov     -48(%rbp), %rbx         /* y */
    vbroadcastsd -16(%rbp), %ymm5   /* beta */

    mov     %rdi, %r15
    and     $-4, %r15

    xor     %r13, %r13              /* j = 0 */
    mov     %rsi, %r14              /* row pointer = A */
.Lp2_row:
    vbroadcastsd (%rbx,%r13,8), %ymm0   /* y[j] */
    vmulpd  %ymm5, %ymm0, %ymm0         /* beta*y[j] */

    xor     %rax, %rax
    cmp     $0, %r15
    je      .Lp2_tail
.Lp2_vec:
    vmovupd (%r14,%rax,8), %ymm1        /* A[j][i..i+3] */
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r11,%rax,8), %ymm2        /* x[i..i+3] */
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    add     $4, %rax
    cmp     %r15, %rax
    jb      .Lp2_vec

.Lp2_tail:
    cmp     %rdi, %rax
    jge     .Lp2_next
.Lp2_tail_loop:
    vmovsd  (%r14,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r11,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)
    inc     %rax
    cmp     %rdi, %rax
    jb      .Lp2_tail_loop

.Lp2_next:
    lea     (%r14,%rdi,8), %r14
    inc     %r13
    cmp     %rdi, %r13
    jb      .Lp2_row

    /* ---------------------------------------------------------------
       Phase 3: x[i] += z[i]
       --------------------------------------------------------------- */
    mov     -40(%rbp), %r11         /* x */
    mov     -56(%rbp), %r12         /* z */
    xor     %rax, %rax
    cmp     $0, %r15
    je      .Lp3_tail
.Lp3_vec:
    vmovupd (%r11,%rax,8), %ymm0
    vmovupd (%r12,%rax,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    add     $4, %rax
    cmp     %r15, %rax
    jb      .Lp3_vec
.Lp3_tail:
    cmp     %rdi, %rax
    jge     .Lp3_done
.Lp3_tail_loop:
    vmovsd  (%r11,%rax,8), %xmm0
    vmovsd  (%r12,%rax,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    inc     %rax
    cmp     %rdi, %rax
    jb      .Lp3_tail_loop
.Lp3_done:

    /* ---------------------------------------------------------------
       Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
       Row-oriented dot products.
       --------------------------------------------------------------- */
    mov     -32(%rbp), %r10         /* w */
    mov     -40(%rbp), %r11         /* x */
    vmovsd  -8(%rbp), %xmm6         /* alpha (scalar) */

    xor     %r13, %r13              /* i */
    mov     %rsi, %r14              /* row ptr */
.Lp4_row:
    vxorpd  %ymm0, %ymm0, %ymm0     /* acc0 */
    vxorpd  %ymm1, %ymm1, %ymm1     /* acc1 */

    xor     %rax, %rax
    mov     %rdi, %r12
    and     $-8, %r12
    cmp     $0, %r12
    je      .Lp4_vec4_setup

.Lp4_vec8:
    vmovupd (%r14,%rax,8), %ymm2
    vmovupd 32(%r14,%rax,8), %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vmovupd 32(%r11,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm5, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $8, %rax
    cmp     %r12, %rax
    jb      .Lp4_vec8

.Lp4_vec4_setup:
    vaddpd  %ymm1, %ymm0, %ymm0
    /* remaining 4-wide chunk */
    cmp     %r15, %rax
    jae     .Lp4_reduce
.Lp4_vec4:
    vmovupd (%r14,%rax,8), %ymm2
    vmovupd (%r11,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %rax
    cmp     %r15, %rax
    jb      .Lp4_vec4

.Lp4_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0      /* xmm0 = partial dot */

    /* scalar tail */
    cmp     %rdi, %rax
    jge     .Lp4_store
.Lp4_tail_loop:
    vmovsd  (%r14,%rax,8), %xmm2
    vmulsd  (%r11,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %rax
    cmp     %rdi, %rax
    jb      .Lp4_tail_loop

.Lp4_store:
    vmulsd  %xmm6, %xmm0, %xmm0
    vmovsd  (%r10,%r13,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%r13,8)

    lea     (%r14,%rdi,8), %r14
    inc     %r13
    cmp     %rdi, %r13
    jb      .Lp4_row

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
