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
        subq    $8, %rsp                /* pad to keep stack aligned */

        /* System V args:
             %rdi = n, %rsi = m, %xmm0 = alpha, %xmm1 = beta,
             %rdx = C, %rcx = A
        */
        vbroadcastsd    %xmm0, %ymm14           /* alpha */
        vbroadcastsd    %xmm1, %ymm15           /* beta  */

        movq    %rdi, %r12                      /* n */
        movq    %rsi, %r13                      /* m */
        movq    %rdx, %r8                       /* C base */
        movq    %rcx, %r9                       /* A base */

        xorq    %r11, %r11                      /* i = 0 */
.Lrow:
        cmpq    %r12, %r11
        jge     .Ldone

        /* Ai = A + i*m */
        movq    %r11, %rax
        imulq   %r13, %rax
        leaq    (%r9,%rax,8), %r15              /* Ai */
        movq    %rax, %r10                      /* i*m (used below) */

        xorq    %rbx, %rbx                      /* j = 0 */
.Lcol:
        cmpq    %r11, %rbx
        jg      .Lnextrow

        /* Aj = A + j*m */
        movq    %rbx, %rax
        imulq   %r13, %rax
        leaq    (%r9,%rax,8), %r14              /* Aj */

        /* dot product sum over k = 0..m-1 */
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6

        xorq    %rcx, %rcx
        movq    %r13, %rax
        shrq    $2, %rax
        cmpq    %rcx, %rax
        jle     .Ltail

.Lvec:
        vmovupd (%r15,%rcx,8), %ymm0
        vmovupd (%r14,%rcx,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5
        addq    $4, %rcx
        cmpq    %rcx, %rax
        jg      .Lvec

.Ltail:
        movq    %rcx, %rax
        shlq    $2, %rax
        cmpq    %rax, %r13
        jle     .Lkdone
        movq    %rax, %rcx

.Lloopn:
        vmovsd  (%r15,%rcx,8), %xmm0
        vmovsd  (%r14,%rcx,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm5, %xmm5
        incq    %rcx
        cmpq    %rcx, %r13
        jg      .Lloopn

.Lkdone:
        /* horizontal sum of ymm5 into xmm7 */
        vextractf128 $1, %ymm5, %xmm6
        vaddpd  %xmm6, %xmm5, %xmm5
        vunpckhpd %xmm5, %xmm5, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm7

        /* C[i*n + j] */
        movq    %r11, %rax
        imulq   %r12, %rax
        addq    %rbx, %rax
        leaq    (%r8,%rax,8), %rax              /* dest */

        vmovsd  (%rax), %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3            /* beta*C */
        vmulsd  %xmm14, %xmm7, %xmm7            /* alpha*sum */
        vaddsd  %xmm7, %xmm3, %xmm3
        vmovsd  %xmm3, (%rax)

        incq    %rbx
        jmp     .Lcol

.Lnextrow:
        incq    %r11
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
