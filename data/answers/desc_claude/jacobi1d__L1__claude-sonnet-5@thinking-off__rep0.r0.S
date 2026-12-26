/* jacobi1d.S
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * SysV AMD64 ABI:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 */
    .text
    .globl jacobi1d
    .type jacobi1d,@function

jacobi1d:
    /* Check n >= 3 (guaranteed by spec, but guard against trivial loop count) */
    cmp     $3, %rsi
    jl      .Ldone

    /* Save callee-saved regs we will use */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r14      /* r14 = tsteps */
    movq    %rsi, %r15      /* r15 = n */
    movq    %rdx, %r12      /* r12 = A */
    movq    %rcx, %r13      /* r13 = B */

    /* count of interior elements = n - 2, loop i=1..n-2 inclusive */
    leaq    -2(%r15), %rbx  /* rbx = n-2 (number of interior elements) */

    movq    $1, %rbp        /* placeholder not used - kept for clarity */

    testq   %r14, %r14
    jle     .Lrestore_done

.Ltstep_loop:
    /* ---- Phase 1: B[i] = (A[i-1]+A[i]+A[i+1])/3  for i=1..n-2 ---- */
    movq    $1, %rsi        /* i = 1 */
    movq    %rbx, %rdx      /* rdx = n-2 = last valid i (inclusive) */

    /* number of elements to process = n-2 */
    movq    %rbx, %r8       /* r8 = count = n-2 */
    cmp     $0, %r8
    jle     .Lphase1_done

    vmovsd  .Lthird(%rip), %xmm15   /* xmm15 = 1/3 scalar, broadcast later */
    vbroadcastsd .Lthird(%rip), %ymm15

    movq    $1, %rcx         /* loop index i, starts at 1 */
    movq    %rbx, %r9        /* r9 = n-2, upper bound (i <= n-2) */

    /* process 4 doubles at a time while (i+3) <= n-2 i.e. i <= n-5 */
.Lphase1_vec:
    movq    %rcx, %rax
    addq    $3, %rax
    cmpq    %r9, %rax
    jg      .Lphase1_scalar_setup

    /* load A[i-1..i+2], A[i..i+3], A[i+1..i+4] */
    leaq    -8(%r12,%rcx,8), %rax   /* &A[i-1] */
    vmovupd (%rax), %ymm0           /* A[i-1..i+2] */
    vmovupd 8(%rax), %ymm1          /* A[i..i+3] */
    vmovupd 16(%rax), %ymm2         /* A[i+1..i+4] */

    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3

    leaq    (%r13,%rcx,8), %rax     /* &B[i] */
    vmovupd %ymm3, (%rax)

    addq    $4, %rcx
    jmp     .Lphase1_vec

.Lphase1_scalar_setup:
    vzeroupper

.Lphase1_scalar:
    cmpq    %r9, %rcx
    jg      .Lphase1_done

    leaq    -8(%r12,%rcx,8), %rax   /* &A[i-1] */
    movsd   (%rax), %xmm0
    movsd   8(%rax), %xmm1
    movsd   16(%rax), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .Lthird(%rip), %xmm0

    leaq    (%r13,%rcx,8), %rax
    movsd   %xmm0, (%rax)

    incq    %rcx
    jmp     .Lphase1_scalar

.Lphase1_done:

    /* ---- Phase 2: A[i] = (B[i-1]+B[i]+B[i+1])/3  for i=1..n-2 ---- */
    cmpq    $0, %rbx
    jle     .Lphase2_done

    vbroadcastsd .Lthird(%rip), %ymm15

    movq    $1, %rcx
    movq    %rbx, %r9

.Lphase2_vec:
    movq    %rcx, %rax
    addq    $3, %rax
    cmpq    %r9, %rax
    jg      .Lphase2_scalar_setup

    leaq    -8(%r13,%rcx,8), %rax   /* &B[i-1] */
    vmovupd (%rax), %ymm0
    vmovupd 8(%rax), %ymm1
    vmovupd 16(%rax), %ymm2

    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3

    leaq    (%r12,%rcx,8), %rax     /* &A[i] */
    vmovupd %ymm3, (%rax)

    addq    $4, %rcx
    jmp     .Lphase2_vec

.Lphase2_scalar_setup:
    vzeroupper

.Lphase2_scalar:
    cmpq    %r9, %rcx
    jg      .Lphase2_done

    leaq    -8(%r13,%rcx,8), %rax   /* &B[i-1] */
    movsd   (%rax), %xmm0
    movsd   8(%rax), %xmm1
    movsd   16(%rax), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .Lthird(%rip), %xmm0

    leaq    (%r12,%rcx,8), %rax
    movsd   %xmm0, (%rax)

    incq    %rcx
    jmp     .Lphase2_scalar

.Lphase2_done:
    decq    %r14
    jnz     .Ltstep_loop

.Lrestore_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
.Ldone:
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthird:
    .double 0.333333333333333333
