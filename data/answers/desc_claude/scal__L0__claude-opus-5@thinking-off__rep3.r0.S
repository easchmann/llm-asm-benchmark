    .text
    .globl scal
    .type scal, @function

/* void scal(long n, double a, double *x)
 *   rdi = n
 *   xmm0 = a
 *   rsi = x
 */
scal:
    testq   %rdi, %rdi
    jle     .Ldone

    /* broadcast a into ymm1 (4 doubles) and keep xmm0 for scalar tail */
    vmovddup %xmm0, %xmm1               /* xmm1 = [a, a] */
    vinsertf128 $1, %xmm1, %ymm1, %ymm1 /* ymm1 = [a, a, a, a] */

    movq    %rdi, %rcx                  /* rcx = remaining count */
    xorl    %eax, %eax                  /* index */

    /* --- align: handle elements one at a time until x+8*i is 32-byte aligned --- */
    movq    %rsi, %rdx
    andl    $31, %edx                   /* byte offset mod 32 */
    jz      .Laligned
    testl   $7, %edx                    /* not 8-byte aligned -> skip alignment loop */
    jnz     .Laligned
    negl    %edx
    andl    $31, %edx
    shrl    $3, %edx                    /* number of doubles to peel (1..3) */
    movl    %edx, %r8d
.Lpeel:
    cmpq    %rcx, %rax
    jae     .Ltail_done
    cmpl    $0, %r8d
    je      .Laligned
    vmulsd  (%rsi,%rax,8), %xmm0, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    incq    %rax
    decl    %r8d
    jmp     .Lpeel

.Laligned:
    /* remaining = rcx - rax */
    movq    %rcx, %r9
    subq    %rax, %r9
    cmpq    $16, %r9
    jb      .Lloop4_setup

    /* main unrolled-by-16 loop */
    movq    %r9, %r10
    andq    $-16, %r10                  /* r10 = count of elements in unrolled part */
    addq    %rax, %r10                  /* end index */
.Lloop16:
    vmulpd  0(%rsi,%rax,8), %ymm1, %ymm2
    vmulpd  32(%rsi,%rax,8), %ymm1, %ymm3
    vmulpd  64(%rsi,%rax,8), %ymm1, %ymm4
    vmulpd  96(%rsi,%rax,8), %ymm1, %ymm5
    vmovupd %ymm2, 0(%rsi,%rax,8)
    vmovupd %ymm3, 32(%rsi,%rax,8)
    vmovupd %ymm4, 64(%rsi,%rax,8)
    vmovupd %ymm5, 96(%rsi,%rax,8)
    addq    $16, %rax
    cmpq    %r10, %rax
    jb      .Lloop16

.Lloop4_setup:
    movq    %rcx, %r9
    subq    %rax, %r9
    cmpq    $4, %r9
    jb      .Ltail
    movq    %r9, %r10
    andq    $-4, %r10
    addq    %rax, %r10
.Lloop4:
    vmulpd  (%rsi,%rax,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rsi,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lloop4

.Ltail:
    cmpq    %rcx, %rax
    jae     .Ltail_done
.Ltail_loop:
    vmulsd  (%rsi,%rax,8), %xmm0, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jb      .Ltail_loop

.Ltail_done:
    vzeroupper
.Ldone:
    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
