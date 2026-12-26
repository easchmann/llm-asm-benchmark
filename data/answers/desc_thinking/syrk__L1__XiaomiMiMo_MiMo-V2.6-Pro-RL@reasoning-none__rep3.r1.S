        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        andq    $-32, %rsp

        /* System V args:
             %rdi = n, %rsi = m, %xmm0 = alpha (scalar), %xmm1 = beta (scalar),
             %rdx = C, %rcx = A
        */

        vbroadcastsd    %xmm0, %ymm13           /* alpha */
        vbroadcastsd    %xmm1, %ymm14           /* beta  */

        movq    %rdi, %r12                      /* n */
        movq    %rsi, %r13                      /* m */
        movq    %rdx, %r8                       /* C base */
        movq    %rcx, %r9                       /* A base */

        xorq    %r14, %r14                      /* i = 0 */
.Lrow:
        cmpq    %r12, %r14
        jge     .Ldone

        /* Ai = A + (i * m) * 8 */
        movq    %r14, %rax
        imulq   %r13, %rax
        leaq    (%r9,%rax,8), %r15              /* Ai */

        /* Ci base index = i * n */
        movq    %r14, %rax
        imulq   %r12, %rax
        movq    %rax, %rbx                      /* i*n */

        xorq    %r11, %r11                      /* j = 0 */
.Lcol:
        cmpq    %r14, %r11
        jg      .Lnextrow

        /* Aj = A + (j * m) * 8 */
        movq    %r11, %rax
        imulq   %r13, %rax
        leaq    (%r9,%rax,8), %r10              /* Aj */

        /* dest = C + (i*n + j) * 8 */
        movq    %rbx, %rax
        addq    %r11, %rax
        leaq    (%r8,%rax,8), %rax              /* dest */

        /* dot product sum over k = 0 .. m-1 */
        vxorpd  %ymm5, %ymm5, %ymm5

        movq    %r13, %rdx
        shrq    $2, %rdx
        testq   %rdx, %rdx
        jz      .Ltail

        xorq    %rcx, %rcx
.Lvec:
        vmovupd (%r15,%rcx,8), %ymm0
        vmovupd (%r10,%rcx,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5
        addq    $4, %rcx
        cmpq    %rdx, %rcx
        jl      .Lvec

.Ltail:
        movq    %rdx, %rcx
        shlq    $2, %rcx
        cmpq    %r13, %rcx
        jge     .Lkdone
.Lloopn:
        vmovsd  (%r15,%rcx,8), %xmm0
        vmovsd  (%r10,%rcx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm5, %xmm5
        incq    %rcx
        cmpq    %r13, %rcx
        jl      .Lloopn

.Lkdone:
        /* horizontal sum of ymm5 into xmm5 */
        vextractf128 $1, %ymm5, %xmm6
        vaddpd  %xmm6, %xmm5, %xmm5
        vunpckhpd %xmm5, %xmm5, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5

        /* C[i][j] = beta * C[i][j] + alpha * sum */
        vmovsd  (%rax), %xmm3
        vmulsd  %xmm14, %xmm3, %xmm3
        vmulsd  %xmm13, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm3, %xmm3
        vmovsd  %xmm3, (%rax)

        incq    %r11
        jmp     .Lcol

.Lnextrow:
        incq    %r14
        jmp     .Lrow

.Ldone:
        vzeroupper
        leaq    -40(%rbp), %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   syrk, .-syrk
