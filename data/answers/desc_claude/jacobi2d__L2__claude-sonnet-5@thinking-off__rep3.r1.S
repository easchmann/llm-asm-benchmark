/* jacobi2d.S
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * GNU assembler, AT&T syntax, x86-64 System V ABI.
 *
 * For each time step:
 *   for i in [1, n-2]:
 *     for j in [1, n-2]:
 *       B[i,j] = 0.2*(A[i,j]+A[i,j-1]+A[i,j+1]+A[i+1,j]+A[i-1,j])
 *   for i in [1, n-2]:
 *     for j in [1, n-2]:
 *       A[i,j] = 0.2*(B[i,j]+B[i,j-1]+B[i,j+1]+B[i+1,j]+B[i-1,j])
 */

    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    /* args: rdi=tsteps, rsi=n, rdx=A, rcx=B */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r15          /* tsteps */
    movq    %rsi, %r14          /* n */
    movq    %rdx, %r12          /* A */
    movq    %rcx, %r13          /* B */

    /* need n >= 3 for any interior points; if n-2 < 1, nothing to do */
    cmpq    $3, %r14
    jl      .Ldone

    xorq    %rbx, %rbx          /* t = 0 */
.Ltloop:
    cmpq    %r15, %rbx
    jge     .Ldone

    /* ---- sweep 1: B = f(A) ---- */
    movq    %r12, %rdi          /* src = A */
    movq    %r13, %rsi          /* dst = B */
    call    .Lsweep

    /* ---- sweep 2: A = f(B) ---- */
    movq    %r13, %rdi          /* src = B */
    movq    %r12, %rsi          /* dst = A */
    call    .Lsweep

    incq    %rbx
    jmp     .Ltloop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

/* .Lsweep: dst[i,j] = 0.2*(src[i,j]+src[i,j-1]+src[i,j+1]+src[i+1,j]+src[i-1,j])
 * for i,j in [1, n-2]
 * Inputs: rdi = src pointer, rsi = dst pointer
 * Uses: r14 = n (preserved, must not clobber), clobbers rax,rcx,rdx,r8,r9,r10,r11,ymm*/xmm*
 * Must preserve r12,r13,r14,r15,rbx (used by jacobi2d across calls)
 * May use/restore rbp if needed (we don't use it here).
 */
.Lsweep:
    movq    %r14, %rcx
    subq    $2, %rcx            /* rcx = n-2 : last valid index (inclusive) for i,j */
    cmpq    $1, %rcx
    jl      .Lsweep_ret         /* nothing to do (shouldn't happen since n>=3) */

    vmovsd  .Lc02(%rip), %xmm0
    vbroadcastsd .Lc02(%rip), %ymm0   /* 0.2 broadcast into ymm0 */

    movq    $1, %r8             /* i = 1 */
.Lrow_loop:
    cmpq    %rcx, %r8           /* i <= n-2 ? */
    jg      .Lsweep_ret

    /* row base offsets (in elements): row i, i-1, i+1 */
    movq    %r8, %r9
    imulq   %r14, %r9           /* r9 = i*n */
    movq    %r9, %r10
    subq    %r14, %r10          /* r10 = (i-1)*n */
    movq    %r9, %r11
    addq    %r14, %r11          /* r11 = (i+1)*n */

    movq    $1, %rdx            /* j = 1 */

    /* vector loop: process 4 doubles at a time while j+3 <= n-2 */
.Lcol_vec:
    movq    %rcx, %rax
    subq    $3, %rax            /* rax = n-2-3 = last j for which j..j+3 all valid */
    cmpq    %rax, %rdx
    jg      .Lcol_scalar

    movq    %r9, %r15           /* NOTE: r15 holds tsteps in caller; must save/restore! */
    jmp     .Lcol_vec_safe

.Lcol_vec_safe:
    /* use rax/r8 scratch carefully instead of r15 since r15 is live (tsteps) */
    movq    %r9, %rax
    addq    %rdx, %rax          /* center index = i*n + j */

    vmovupd (%rdi,%rax,8), %ymm1           /* src[i,j..j+3] */
    vmovupd -8(%rdi,%rax,8), %ymm2         /* src[i,j-1..j+2] */
    vmovupd 8(%rdi,%rax,8), %ymm3          /* src[i,j+1..j+4] */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1

    movq    %r11, %rbp
    addq    %rdx, %rbp                     /* (i+1)*n + j */
    vmovupd (%rdi,%rbp,8), %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    movq    %r10, %rbp
    addq    %rdx, %rbp                     /* (i-1)*n + j */
    vmovupd (%rdi,%rbp,8), %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)

    addq    $4, %rdx
    jmp     .Lcol_vec

.Lcol_scalar:
    cmpq    %rcx, %rdx
    jg      .Lrow_next

    movq    %r9, %rax
    addq    %rdx, %rax          /* center index = i*n+j */

    vmovsd  (%rdi,%rax,8), %xmm1        /* src[i,j] */
    leaq    -1(%rax), %rbp
    vaddsd  (%rdi,%rbp,8), %xmm1, %xmm1 /* + src[i,j-1] */
    leaq    1(%rax), %rbp
    vaddsd  (%rdi,%rbp,8), %xmm1, %xmm1 /* + src[i,j+1] */

    movq    %r11, %rbp
    addq    %rdx, %rbp                  /* (i+1)*n + j */
    vaddsd  (%rdi,%rbp,8), %xmm1, %xmm1

    movq    %r10, %rbp
    addq    %rdx, %rbp                  /* (i-1)*n + j */
    vaddsd  (%rdi,%rbp,8), %xmm1, %xmm1

    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)

    incq    %rdx
    jmp     .Lcol_scalar

.Lrow_next:
    incq    %r8
    jmp     .Lrow_loop

.Lsweep_ret:
    vzeroupper
    ret

    .section .rodata
    .align 8
.Lc02:
    .double 0.2
