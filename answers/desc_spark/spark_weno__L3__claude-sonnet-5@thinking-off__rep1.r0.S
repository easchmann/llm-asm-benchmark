/* spark_weno.S
 * void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp)
 *
 * SysV AMD64:
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 *   xmm0 = smalldens
 *   xmm1 = smallpres
 *   rcx = qm
 *   r8  = qp
 */

    .text
    .globl spark_weno
    .type spark_weno,@function

/* Stack layout (relative to rbp) for saved args / loop state:
 *  we keep n, q, flat, qm, qp, smalldens, smallpres across the loop.
 *  Use callee-saved regs for pointers and a saved xmm for smalldens/smallpres
 *  (xmm6/xmm7 are callee-saved only on Windows; on SysV all xmm are caller-saved,
 *  so we must preserve them on stack ourselves across the loop - but since we
 *  don't call any function, we can just keep them in xmm registers untouched
 *  by our own code, selecting registers we don't clobber for them).
 */

spark_weno:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp        /* keep 16-byte alignment, scratch space */

    /* save smalldens/smallpres into xmm9/xmm10 (not used elsewhere) */
    movsd   %xmm0, %xmm9
    movsd   %xmm1, %xmm10

    /* registers:
     * r12 = i (loop counter)
     * r13 = n
     * r14 = q base pointer (points to cell -2, i.e. q[0])
     * r15 = flat
     * rbx = qm
     * r10 = qp (we'll keep in a callee saved via stack since we ran out; use r11? r11 is caller-saved but fine since no calls)
     */
    mov     %rdi, %r13        /* n */
    mov     %rsi, %r14        /* q */
    mov     %rdx, %r15        /* flat */
    mov     %rcx, %rbx        /* qm */
    mov     %r8,  %r11        /* qp */

    xor     %r12, %r12        /* i = 0 */

    test    %r13, %r13
    jle     .Ldone

.Lloop_i:
    /* cell index i, s2 cell index = i, we need cells i-2..i+2
     * In q array, cell -2 is at index 0 (since q holds cells numbered -2..n+1)
     * so cell index "c" (actual cell number) maps to q offset: (c+2)*7*8 bytes
     * For s0..s4 = cells i-2..i+2:
     *   s0 -> cell (i-2) -> q offset = (i-2+2)*56 = i*56
     *   s1 -> cell (i-1) -> offset = (i+1)*56
     *   s2 -> cell (i)   -> offset = (i+2)*56
     *   s3 -> cell (i+1) -> offset = (i+3)*56
     *   s4 -> cell (i+2) -> offset = (i+4)*56
     */
    mov     %r12, %rax
    imul    $56, %rax, %rax
    add     %r14, %rax        /* rax = &q[i*56] = s0 base pointer */

    /* load flat[i] into xmm8 */
    mov     %r12, %rcx
    movsd   (%r15,%rcx,8), %xmm8

    /* compute 1 - flat[i] into xmm11 */
    movsd   .Lone(%rip), %xmm11
    subsd   %xmm8, %xmm11

    /* qm/qp output offsets: i*7*8 = i*56 */
    mov     %r12, %rdx
    imul    $56, %rdx, %rdx
    lea     (%rbx,%rdx), %r9    /* qm output ptr for this cell */
    lea     (%r11,%rdx), %r10   /* qp output ptr for this cell */

    /* loop over 7 variables */
    xor     %rcx, %rcx          /* v = 0 */
.Lloop_v:
    /* load s0..s4 for variable v:
     * s0 at rax + v*8
     * s1 at rax + 56 + v*8
     * s2 at rax + 112 + v*8
     * s3 at rax + 168 + v*8
     * s4 at rax + 224 + v*8
     */
    mov     %rcx, %rdx
    shl     $3, %rdx            /* v*8 */

    movsd   (%rax,%rdx), %xmm0       /* s0 */
    movsd   56(%rax,%rdx), %xmm1     /* s1 */
    movsd   112(%rax,%rdx), %xmm2    /* s2 */
    movsd   168(%rax,%rdx), %xmm3    /* s3 */
    movsd   224(%rax,%rdx), %xmm4    /* s4 */

    /* --- compute b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 --- */
    /* t1 = s0 - 2*s1 + s2 */
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6          /* 2*s1 */
    subsd   %xmm6, %xmm5          /* s0 - 2*s1 */
    addsd   %xmm2, %xmm5          /* + s2 */
    mulsd   %xmm5, %xmm5          /* (.)^2 */
    mulsd   .Lc_13_12(%rip), %xmm5

    /* t2 = s0 - 4*s1 + 3*s2 */
    movsd   %xmm0, %xmm6
    movsd   %xmm1, %xmm7
    mulsd   .Lc_4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lc_3(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc_1_4(%rip), %xmm6

    addsd   %xmm6, %xmm5          /* xmm5 = b1 */
    movsd   %xmm5, %xmm12         /* save b1 */

    /* --- b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 --- */
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc_13_12(%rip), %xmm5

    movsd   %xmm1, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc_1_4(%rip), %xmm6

    addsd   %xmm6, %xmm5          /* xmm5 = b2 */
    movsd   %xmm5, %xmm13

    /* --- b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 --- */
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc_13_12(%rip), %xmm5

    movsd   %xmm2, %xmm6
    mulsd   .Lc_3(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc_4(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc_1_4(%rip), %xmm6

    addsd   %xmm6, %xmm5          /* xmm5 = b3 */
    movsd   %xmm5, %xmm14

    /* tau = |b1 - b3| */
    movsd   %xmm12, %xmm5
    subsd   %xmm14, %xmm5
    movsd   .Lmask_abs(%rip), %xmm6
    andpd   %xmm6, %xmm5          /* xmm5 = tau */

    /* c1 = 1 + tau/(b1+eps) */
    movsd   %xmm12, %xmm6
    addsd   .Leps(%rip), %xmm6
    movsd   %xmm5, %xmm7
    divsd   %xmm6, %xmm7
    addsd   .Lone(%rip), %xmm7
    movsd   %xmm7, %xmm12          /* c1 */

    /* c2 */
    movsd   %xmm13, %xmm6
    addsd   .Leps(%rip), %xmm6
    movsd   %xmm5, %xmm7
    divsd   %xmm6, %xmm7
    addsd   .Lone(%rip), %xmm7
    movsd   %xmm7, %xmm13          /* c2 */

    /* c3 */
    movsd   %xmm14, %xmm6
    addsd   .Leps(%rip), %xmm6
    movsd   %xmm5, %xmm7
    divsd   %xmm6, %xmm7
    addsd   .Lone(%rip), %xmm7
    movsd   %xmm7, %xmm14          /* c3 */

    /* --- Right face candidates ---
     * r1 = (2 s0 - 7 s1 + 11 s2)/6
     * r2 = (-s1 + 5 s2 + 2 s3)/6
     * r3 = (2 s2 + 5 s3 - s4)/6
     */
    movsd   %xmm0, %xmm5
    mulsd   .Lc_2(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .Lc_7(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lc_11(%rip), %xmm6
    addsd   %xmm6, %xmm5
    mulsd   .Lc_1_6(%rip), %xmm5    /* r1 in xmm5 */

    movsd   %xmm1, %xmm6
    negpd   %xmm6, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lc_5(%rip), %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc_2(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   .Lc_1_6(%rip), %xmm6    /* r2 in xmm6 */

    movsd   %xmm2, %xmm7
    mulsd   .Lc_2(%rip), %xmm7
    movsd   %xmm3, %xmm15
    mulsd   .Lc_5(%rip), %xmm15
    addsd   %xmm15, %xmm7
    subsd   %xmm4, %xmm7
    mulsd   .Lc_1_6(%rip), %xmm7    /* r3 in xmm7 */

    /* weights: w1=0.1*c1, w2=0.6*c2, w3=0.3*c3, normalize */
    movsd   %xmm12, %xmm15
    mulsd   .Lc_0_1(%rip), %xmm15   /* w1 */
    /* stash r1,r2,r3,w1 on stack temporarily since we need more xmm regs */
    movsd   %xmm5, -8(%rsp)
    movsd   %xmm6, -16(%rsp)
    movsd   %xmm7, -24(%rsp)
    movsd   %xmm15, -32(%rsp)

    movsd   %xmm13, %xmm15
    mulsd   .Lc_0_6(%rip), %xmm15   /* w2 */
    movsd   %xmm15, -40(%rsp)

    movsd   %xmm14, %xmm15
    mulsd   .Lc_0_3(%rip), %xmm15   /* w3 */
    movsd   %xmm15, -48(%rsp)

    /* sum = w1+w2+w3 */
    movsd   -32(%rsp), %xmm5
    movsd   -40(%rsp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -48(%rsp), %xmm6
    addsd   %xmm6, %xmm5           /* xmm5 = sum */

    /* right = (w1*r1 + w2*r2 + w3*r3)/sum */
    movsd   -32(%rsp), %xmm6
    movsd   -8(%rsp), %xmm7
    mulsd   %xmm7, %xmm6           /* w1*r1 */
    movsd   -40(%rsp), %xmm7
    movsd   -16(%rsp), %xmm15
    mulsd   %xmm15, %xmm7          /* w2*r2 */
    addsd   %xmm7, %xmm6
    movsd   -48(%rsp), %xmm7
    movsd   -24(%rsp), %xmm15
    mulsd   %xmm15, %xmm7          /* w3*r3 */
    addsd   %xmm7, %xmm6
    divsd   %xmm5, %xmm6           /* xmm6 = right (unmixed) */
    movsd   %xmm6, -56(%rsp)       /* store right */

    /* --- Left face candidates ---
     * l1 = (-s0 + 5 s1 + 2 s2)/6
     * l2 = (2 s1 + 5 s2 - s3)/6
     * l3 = (11 s2 - 7 s3 + 2 s4)/6
     */
    movsd   %xmm0, %xmm5
    negpd   %xmm5, %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .Lc_5(%rip), %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lc_2(%rip), %xmm6
    addsd   %xmm6, %xmm5
    mulsd   .Lc_1_6(%rip), %xmm5    /* l1 */

    movsd   %xmm1, %xmm6
    mulsd   .Lc_2(%rip), %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lc_5(%rip), %xmm7
    addsd   %xmm7, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   .Lc_1_6(%rip), %xmm6    /* l2 */

    movsd   %xmm2, %xmm7
    mulsd   .Lc_11(%rip), %xmm7
    movsd   %xmm3, %xmm15
    mulsd   .Lc_7(%rip), %xmm15
    subsd   %xmm15, %xmm7
    movsd   %xmm4, %xmm15
    mulsd   .Lc_2(%rip), %xmm15
    addsd   %xmm15, %xmm7
    mulsd   .Lc_1_6(%rip), %xmm7    /* l3 */

    movsd   %xmm5, -64(%rsp)
    movsd   %xmm6, -72(%rsp)
    movsd   %xmm7, -80(%rsp)

    /* weights for left: w1=0.3*c1, w2=0.6*c2, w3=0.1*c3 */
    movsd   %xmm12, %xmm15
    mulsd   .Lc_0_3(%rip), %xmm15
    movsd   %xmm15, -88(%rsp)
    movsd   %xmm13, %xmm15
    mulsd   .Lc_0_6(%rip), %xmm15
    movsd   %xmm15, -96(%rsp)
    movsd   %xmm14, %xmm15
    mulsd   .Lc_0_1(%rip), %xmm15
    movsd   %xmm15, -104(%rsp)

    movsd   -88(%rsp), %xmm5
    movsd   -96(%rsp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -104(%rsp), %xmm6
    addsd   %xmm6, %xmm5            /* sum */

    movsd   -88(%rsp), %xmm6
    movsd   -64(%rsp), %xmm7
    mulsd   %xmm7, %xmm6
    movsd   -96(%rsp), %xmm7
    movsd   -72(%rsp), %xmm15
    mulsd   %xmm15, %xmm7
    addsd   %xmm7, %xmm6
    movsd   -104(%rsp), %xmm7
    movsd   -80(%rsp), %xmm15
    mulsd   %xmm15, %xmm7
    addsd   %xmm7, %xmm6
    divsd   %xmm5, %xmm6             /* xmm6 = left (unmixed) */

    /* now xmm6 = left_raw, stack(-56) = right_raw, xmm2 = s2 */
    /* mix with flat: face = flat*face + (1-flat)*s2 */
    movsd   -56(%rsp), %xmm5         /* right_raw */
    mulsd   %xmm8, %xmm5
    movsd   %xmm2, %xmm7
    mulsd   %xmm11, %xmm7
    addsd   %xmm7, %xmm5             /* right_mixed */

    mulsd   %xmm8, %xmm6
    movsd   %xmm2, %xmm7
    mulsd   %xmm11, %xmm7
    addsd   %xmm7, %xmm6             /* left_mixed */

    /* condition: (right - s2)*(s2 - left) <= 0 => both become s2 */
    movsd   %xmm5, %xmm7
    subsd   %xmm2, %xmm7             /* right - s2 */
    movsd   %xmm2, %xmm15
    subsd   %xmm6, %xmm15            /* s2 - left */
    mulsd   %xmm15, %xmm7            /* product */

    xorpd   %xmm15, %xmm15
    comisd  %xmm15, %xmm7
    /* if product <= 0, set both to s2 */
    jbe     .Lmonotone_reset
    jmp     .Lstore_faces

.Lmonotone_reset:
    movsd   %xmm2, %xmm5
    movsd   %xmm2, %xmm6

.Lstore_faces:
    /* store qm (left) and qp (right) for this variable */
    movsd   %xmm6, (%r9,%rdx)
    movsd   %xmm5, (%r10,%rdx)

    inc     %rcx
    cmp     $7, %rcx
    jl      .Lloop_v

    /* clamp density (var 0) and pressure (var 4) to minimums */
    movsd   (%r9), %xmm0          /* qm density */
    maxsd   %xmm9, %xmm0
    movsd   %xmm0, (%r9)
    movsd   (%r10), %xmm0         /* qp density */
    maxsd   %xmm9, %xmm0
    movsd   %xmm0, (%r10)

    movsd   32(%r9), %xmm0        /* qm pressure, var4*8=32 */
    maxsd   %xmm10, %xmm0
    movsd   %xmm0, 32(%r9)
    movsd   32(%r10), %xmm0
    maxsd   %xmm10, %xmm0
    movsd   %xmm0, 32(%r10)

    inc     %r12
    cmp     %r13, %r12
    jl      .Lloop_i

.Ldone:
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size spark_weno, .-spark_weno

    .section .rodata
    .align 16
.Lone:
    .double 1.0
.Leps:
    .double 1e-36
.Lc_13_12:
    .double 1.0833333333333333
.Lc_1_4:
    .double 0.25
.Lc_2:
    .double 2.0
.Lc_3:
    .double 3.0
.Lc_4:
    .double 4.0
.Lc_5:
    .double 5.0
.Lc_7:
    .double 7.0
.Lc_11:
    .double 11.0
.Lc_1_6:
    .double 0.16666666666666666
.Lc_0_1:
    .double 0.1
.Lc_0_3:
    .double 0.3
.Lc_0_6:
    .double 0.6
.Lmask_abs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
