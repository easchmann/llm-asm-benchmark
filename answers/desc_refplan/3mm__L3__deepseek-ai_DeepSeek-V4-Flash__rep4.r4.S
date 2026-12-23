    .text
    .globl mm3

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save sizes in callee-saved registers */
    movq    %rdi, %rbp   /* ni */
    movq    %rsi, %r12   /* nj */
    movq    %rdx, %r13   /* nk */
    movq    %rcx, %r14   /* nl */
    movq    %r8,  %r15   /* nm */

    /* Load pointer arguments from stack:
       56(%rsp)=A, 64(%rsp)=B, 72(%rsp)=F, 80(%rsp)=C, 88(%rsp)=D, 96(%rsp)=G */
    movq    56(%rsp), %r10   /* A */
    movq    64(%rsp), %r11   /* B */
    movq    72(%rsp), %rdi   /* F */
    movq    80(%rsp), %rsi   /* C */
    movq    88(%rsp), %rdx   /* D */
    movq    96(%rsp), %rcx   /* G */

    /* ---- 1. E = A*B : ni x nk * nk x nj -> ni x nj ---- */
    xorl    %ebx, %ebx       /* i = 0 */
.Lout1:
    cmpq    %rbp, %rbx
    jge     .Ldone1
    /* rowE = E + i*nj */
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r9,%rax,8), %r8
    /* zero row */
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzer1:
    cmpq    %r12, %rax
    jge     .Lzer1tail
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lzer1
.Lzer1tail:
    cmpq    %r12, %rax
    jge     .Lzer1done
    movq    $0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzer1tail
.Lzer1done:

    xorl    %ecx, %ecx       /* k = 0 */
.Lk1:
    cmpq    %r13, %rcx
    jge     .Lnext1
    /* broadcast A[i][k] */
    movq    %rbx, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax
    vbroadcastsd (%r10,%rax,8), %ymm0
    /* rowZ = B + k*nj */
    movq    %rcx, %rax
    imulq   %r12, %rax
    leaq    (%r11,%rax,8), %rsi   /* use rsi as scratch for rowZ */

    xorl    %eax, %eax       /* j = 0 */
.Lj1:
    cmpq    %r12, %rax
    jge     .Lk1inc
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lj1
.Lk1inc:
    cmpq    %r12, %rax
    jge     .Lk1done
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Lk1inc
.Lk1done:
    incq    %rcx
    jmp     .Lk1

.Lnext1:
    incq    %rbx
    jmp     .Lout1
.Ldone1:

    /* ---- 2. F = C*D : nj x nm * nm x nl -> nj x nl ---- */
    xorl    %ebx, %ebx       /* i = 0 */
.Lout2:
    cmpq    %r12, %rbx
    jge     .Ldone2
    /* rowF = F + i*nl */
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    (%rdi,%rax,8), %r8
    /* zero row */
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzer2:
    cmpq    %r14, %rax
    jge     .Lzer2tail
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lzer2
.Lzer2tail:
    cmpq    %r14, %rax
    jge     .Lzer2done
    movq    $0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzer2tail
.Lzer2done:

    xorl    %ecx, %ecx       /* k = 0 */
.Lk2:
    cmpq    %r15, %rcx
    jge     .Lnext2
    /* broadcast C[i][k] */
    movq    %rbx, %rax
    imulq   %r15, %rax
    addq    %rcx, %rax
    vbroadcastsd (%rsi,%rax,8), %ymm0
    /* rowZ = D + k*nl */
    movq    %rcx, %rax
    imulq   %r14, %rax
    leaq    (%rdx,%rax,8), %rsi   /* use rsi as scratch for rowZ */

    xorl    %eax, %eax       /* j = 0 */
.Lj2:
    cmpq    %r14, %rax
    jge     .Lk2inc
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lj2
.Lk2inc:
    cmpq    %r14, %rax
    jge     .Lk2done
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Lk2inc
.Lk2done:
    incq    %rcx
    jmp     .Lk2

.Lnext2:
    incq    %rbx
    jmp     .Lout2
.Ldone2:

    /* ---- 3. G = E*F : ni x nj * nj x nl -> ni x nl ---- */
    xorl    %ebx, %ebx       /* i = 0 */
.Lout3:
    cmpq    %rbp, %rbx
    jge     .Ldone3
    /* rowG = G + i*nl */
    movq    %rbx, %rax
    imulq   %r14, %rax
    leaq    (%rcx,%rax,8), %r8   /* rcx holds G pointer */
    /* zero row */
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
.Lzer3:
    cmpq    %r14, %rax
    jge     .Lzer3tail
    vmovupd %ymm0, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lzer3
.Lzer3tail:
    cmpq    %r14, %rax
    jge     .Lzer3done
    movq    $0, (%r8,%rax,8)
    incq    %rax
    jmp     .Lzer3tail
.Lzer3done:

    xorl    %ecx, %ecx       /* k = 0 */
.Lk3:
    cmpq    %r12, %rcx
    jge     .Lnext3
    /* broadcast E[i][k] */
    movq    %rbx, %rax
    imulq   %r12, %rax
    addq    %rcx, %rax
    vbroadcastsd (%r9,%rax,8), %ymm0
    /* rowZ = F + k*nl */
    movq    %rcx, %rax
    imulq   %r14, %rax
    leaq    (%rdi,%rax,8), %rsi   /* use rsi as scratch for rowZ */

    xorl    %eax, %eax       /* j = 0 */
.Lj3:
    cmpq    %r14, %rax
    jge     .Lk3inc
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lj3
.Lk3inc:
    cmpq    %r14, %rax
    jge     .Lk3done
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Lk3inc
.Lk3done:
    incq    %rcx
    jmp     .Lk3

.Lnext3:
    incq    %rbx
    jmp     .Lout3
.Ldone3:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
