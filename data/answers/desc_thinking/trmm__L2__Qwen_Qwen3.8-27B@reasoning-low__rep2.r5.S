.text
.globl trmm
.type trmm, @function
.code64

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments: %rdi=m, %rsi=n, %xmm0=alpha, %rdx=A, %rcx=B */
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    /* Broadcast alpha to YMM */
    vmovddup    %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm0

    /* Row strides in bytes: r10 = m*8, r11 = n*8 */
    movq    %r12, %r10
    imulq   $8, %r10
    movq    %r13, %r11
    imulq   $8, %r11

    xorl    %ebx, %ebx          /* i = 0 */

.Lrow_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    /* r9 = &B[i][0] */
    movq    %rbx, %rax
    imulq   %r11, %rax
    leaq    (%r15,%rax), %r9

    /* r8 = &A[0][i] (base of column i in A) */
    movq    %rbx, %rax
    salq    $3, %rax
    leaq    (%r14,%rax), %r8

    /* Column loop in groups of 4 */
    xorl    %ecx, %ecx
    movq    %r13, %rdx

.Lcol_loop:
    cmpq    $4, %rdx
    jl      .Lcol_tail

    /* ymm2 = B[i][col..col+3] */
    vmovupd (%r9,%rcx,1), %ymm2

    /* Set up k-loop starting at k=i+1 */
    leaq    (%r9,%r11), %rsi    /* rsi = &B[i+1][0] */
    addq    %rcx, %rsi           /* rsi = &B[i+1][col] */

    leaq    1(%rbx), %rax
    imulq   %r10, %rax
    leaq    (%r8,%rax), %rdi     /* rdi = &A[i+1][i] */

    leaq    1(%rbx), %rax       /* k = i+1 */

.Lk_loop:
    cmpq    %r12, %rax
    jge     .Lk_done

    vmovupd (%rsi), %ymm1
    vmovsd  (%rdi), %xmm3
    vbroadcastsd %xmm3, %ymm3
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2

    addq    %r11, %rsi
    addq    %r10, %rdi
    incq    %rax
    jmp     .Lk_loop

.Lk_done:
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r9,%rcx,1)

    addq    $32, %rcx
    subq    $4, %rdx
    jmp     .Lcol_loop

.Lcol_tail:
    testq   %rdx, %rdx
    jz      .Lrow_done

.Lcol_tail_loop:
    vmovsd  (%r9,%rcx,1), %xmm4

    leaq    (%r9,%r11), %rsi    /* rsi = &B[i+1][0] */
    addq    %rcx, %rsi           /* rsi = &B[i+1][col] */

    leaq    1(%rbx), %rax
    imulq   %r10, %rax
    leaq    (%r8,%rax), %rdi     /* rdi = &A[i+1][i] */

    leaq    1(%rbx), %rax        /* k = i+1 */

.Ltail_k_loop:
    cmpq    %r12, %rax
    jge     .Ltail_k_done

    vmovsd  (%rsi), %xmm5
    vmovsd  (%rdi), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    addq    %r11, %rsi
    addq    %r10, %rdi
    incq    %rax
    jmp     .Ltail_k_loop

.Ltail_k_done:
    vmulsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%rcx,1)

    addq    $8, %rcx
    decq    %rdx
    jnz     .Lcol_tail_loop

.Lrow_done:
    incq    %rbx
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmm, .-trmm
