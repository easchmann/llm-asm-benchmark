    .text
    .globl mm3

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Stack layout after pushing 6 registers:
       0(%rsp) = saved r15
       8(%rsp) = saved r14
       16(%rsp) = saved r13
       24(%rsp) = saved r12
       32(%rsp) = saved rbx
       40(%rsp) = saved rbp
       48(%rsp) = return address
       56(%rsp) = A
       64(%rsp) = B
       72(%rsp) = F
       80(%rsp) = C
       88(%rsp) = D
       96(%rsp) = G
    */

    /* Save original parameters in callee-saved registers */
    movq    %rdi, %rbp              /* ni */
    movq    %rsi, %r12              /* nj */
    movq    %rdx, %r13              /* nk */
    movq    %rcx, %r14              /* nl */
    movq    %r8,  %r15              /* nm */
    /* E remains in r9 */

    /* Load stack arguments */
    movq    56(%rsp), %rax          /* A */
    movq    64(%rsp), %rdx          /* B */
    movq    72(%rsp), %rcx          /* F */
    movq    80(%rsp), %rsi          /* C */
    movq    88(%rsp), %rdi          /* D */
    movq    96(%rsp), %r8           /* G */

    /* Assign registers:
       r9  = E
       r10 = A
       r11 = B
       rcx = F
       rsi = C
       rdx = D
       rdi = G
    */
    movq    %rax, %r10              /* A */
    movq    %rdx, %r11              /* B */
    movq    %rcx, %rcx              /* F (no change) */
    movq    %rsi, %rsi              /* C (no change) */
    movq    %rdi, %rdx              /* D */
    movq    %r8,  %rdi              /* G */

    /* ============ 1. E = A * B (ni x nk) * (nk x nj) -> ni x nj ============ */
    /* p=ni(rbp), r=nk(r13), q=nj(r12) */
    xorl    %ebx, %ebx              /* i = 0 */
.Louter1:
    cmpq    %rbp, %rbx
    jge     .Ldone1

    /* row E + i*nj */
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r9,%rax,8), %r8       /* rowp = E + i*nj */

    /* zero row (vector + scalar tail) */
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero1:
    cmpq    %r12, %rax
    jge     .Lzero1_tail
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lzero1
.Lzero1_tail:
    cmpq    %r12, %rax
    jge     .Lzero1_done
    movq    $0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzero1_tail
.Lzero1_done:

    /* k loop */
    xorl    %ecx, %ecx              /* k = 0 */
.Lk1:
    cmpq    %r13, %rcx
    jge     .Lnext1

    /* broadcast A[i][k] */
    movq    %rbx, %rax
    imulq   %r13, %rax              /* i*nk */
    addq    %rcx, %rax
    vbroadcastsd (%r10,%rax,8), %ymm0

    /* rowZ = B + k*nj */
    movq    %rcx, %rax
    imulq   %r12, %rax              /* k*nj */
    leaq    (%r11,%rax,8), %r13     /* use r13 as scratch */

    /* inner j loop (vector) */
    xorl    %eax, %eax              /* j = 0 */
.Lj1:
    cmpq    %r12, %rax
    jge     .Lk1_inc
    vmovupd (%r13,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lj1
.Lk1_inc:
    /* scalar tail */
    cmpq    %r12, %rax
    jge     .Lk1_done
    vmovsd  (%r13,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Lk1_inc
.Lk1_done:
    incq    %rcx
    jmp     .Lk1

.Lnext1:
    incq    %rbx
    jmp     .Louter1
.Ldone1:

    /* ============ 2. F = C * D (nj x nm) * (nm x nl) -> nj x nl ============ */
    /* p=nj(r12), r=nm(r15), q=nl(r14) */
    xorl    %ebx, %ebx              /* i = 0 */
.Louter2:
    cmpq    %r12, %rbx
    jge     .Ldone2

    /* rowF = F + i*nl */
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    (%rcx,%rax,8), %r8      /* rowp = F + i*nl */

    /* zero row */
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero2:
    cmpq    %r14, %rax
    jge     .Lzero2_tail
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lzero2
.Lzero2_tail:
    cmpq    %r14, %rax
    jge     .Lzero2_done
    movq    $0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzero2_tail
.Lzero2_done:

    /* k loop */
    xorl    %edx, %edx              /* k = 0 */
.Lk2:
    cmpq    %r15, %rdx
    jge     .Lnext2

    /* broadcast C[i][k] */
    movq    %rbx, %rax
    imulq   %r15, %rax              /* i*nm */
    addq    %rdx, %rax
    vbroadcastsd (%rsi,%rax,8), %ymm0

    /* rowZ = D + k*nl */
    movq    %rdx, %rax
    imulq   %r14, %rax              /* k*nl */
    leaq    (%rdx,%rax,8), %r15     /* use r15 as scratch */

    /* inner j loop */
    xorl    %eax, %eax              /* j = 0 */
.Lj2:
    cmpq    %r14, %rax
    jge     .Lk2_inc
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lj2
.Lk2_inc:
    cmpq    %r14, %rax
    jge     .Lk2_done
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Lk2_inc
.Lk2_done:
    incq    %rdx
    jmp     .Lk2

.Lnext2:
    incq    %rbx
    jmp     .Louter2
.Ldone2:

    /* ============ 3. G = E * F (ni x nj) * (nj x nl) -> ni x nl ============ */
    /* p=ni(rbp), r=nj(r12), q=nl(r14) */
    /* E in r9, F in rcx, G in rdi */
    xorl    %ebx, %ebx              /* i = 0 */
.Louter3:
    cmpq    %rbp, %rbx
    jge     .Ldone3

    /* rowG = G + i*nl */
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    (%rdi,%rax,8), %r8      /* rowp = G + i*nl */

    /* zero row */
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzero3:
    cmpq    %r14, %rax
    jge     .Lzero3_tail
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lzero3
.Lzero3_tail:
    cmpq    %r14, %rax
    jge     .Lzero3_done
    movq    $0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzero3_tail
.Lzero3_done:

    /* k loop */
    xorl    %edx, %edx              /* k = 0 */
.Lk3:
    cmpq    %r12, %rdx
    jge     .Lnext3

    /* broadcast E[i][k] */
    movq    %rbx, %rax
    imulq   %r12, %rax              /* i*nj */
    addq    %rdx, %rax
    vbroadcastsd (%r9,%rax,8), %ymm0

    /* rowZ = F + k*nl */
    movq    %rdx, %rax
    imulq   %r14, %rax              /* k*nl */
    leaq    (%rcx,%rax,8), %r15     /* use r15 as scratch */

    /* inner j loop */
    xorl    %eax, %eax              /* j = 0 */
.Lj3:
    cmpq    %r14, %rax
    jge     .Lk3_inc
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lj3
.Lk3_inc:
    cmpq    %r14, %rax
    jge     .Lk3_done
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Lk3_inc
.Lk3_done:
    incq    %rdx
    jmp     .Lk3

.Lnext3:
    incq    %rbx
    jmp     .Louter3
.Ldone3:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
