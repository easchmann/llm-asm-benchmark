/* jacobi2d: 2-D 5-point Jacobi stencil, x86-64 / AVX
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i < n-1; i++)
 *         for (j = 1; j < n-1; j++)
 *           B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j]);
 *       for (i = 1; i < n-1; i++)
 *         for (j = 1; j < n-1; j++)
 *           A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j]);
 *   }
 *
 * call-id: 524948
 */

    .section .rodata
    .align 8
.LC02:
    .double 0.2

    .text

/* ------------------------------------------------------------------
 * Register usage inside the kernel macro:
 *   %rdx  : A                (preserved)
 *   %rcx  : B                (preserved)
 *   %r8   : src row cursor (points at src[i*n + 1])
 *   %r9   : dst row cursor (points at dst[i*n + 1])
 *   %r11  : row stride in bytes  ( n*8 )
 *   %r12  : -row stride in bytes
 *   %r13  : remaining time steps
 *   %r15  : interior element count per row ( n-2 )
 *   %rbp  : remaining interior rows
 *   %rax  : src element cursor
 *   %rbx  : dst element cursor
 *   %r10  : remaining elements in current row
 *   %ymm15: broadcast 0.2
 *
 * The additions are performed in exactly the reference order:
 *   ((((c + left) + right) + down) + up) * 0.2
 * so vectorized and scalar paths are bit-identical.
 * ------------------------------------------------------------------ */

.macro STENCIL
    mov     %r15, %rbp                  /* rows = n-2  (>= 1) */
.Lrow\@:
    mov     %r8, %rax                   /* src cursor */
    mov     %r9, %rbx                   /* dst cursor */
    mov     %r15, %r10                  /* k = n-2 */

    cmp     $8, %r10
    jl      .Lchk4\@

    .align 16
.Lv8\@:
    vmovupd (%rax), %ymm0
    vmovupd 32(%rax), %ymm1
    vaddpd  -8(%rax), %ymm0, %ymm0
    vaddpd  24(%rax), %ymm1, %ymm1
    vaddpd  8(%rax), %ymm0, %ymm0
    vaddpd  40(%rax), %ymm1, %ymm1
    vaddpd  (%rax,%r11,1), %ymm0, %ymm0
    vaddpd  32(%rax,%r11,1), %ymm1, %ymm1
    vaddpd  (%rax,%r12,1), %ymm0, %ymm0
    vaddpd  32(%rax,%r12,1), %ymm1, %ymm1
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmovupd %ymm0, (%rbx)
    vmovupd %ymm1, 32(%rbx)
    add     $64, %rax
    add     $64, %rbx
    sub     $8, %r10
    cmp     $8, %r10
    jge     .Lv8\@

.Lchk4\@:
    cmp     $4, %r10
    jl      .Ltail\@

    vmovupd (%rax), %ymm0
    vaddpd  -8(%rax), %ymm0, %ymm0
    vaddpd  8(%rax), %ymm0, %ymm0
    vaddpd  (%rax,%r11,1), %ymm0, %ymm0
    vaddpd  (%rax,%r12,1), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx)
    add     $32, %rax
    add     $32, %rbx
    sub     $4, %r10

.Ltail\@:
    test    %r10, %r10
    jz      .Lrowend\@
.Lt1\@:
    vmovsd  (%rax), %xmm0
    vaddsd  -8(%rax), %xmm0, %xmm0
    vaddsd  8(%rax), %xmm0, %xmm0
    vaddsd  (%rax,%r11,1), %xmm0, %xmm0
    vaddsd  (%rax,%r12,1), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx)
    add     $8, %rax
    add     $8, %rbx
    dec     %r10
    jnz     .Lt1\@

.Lrowend\@:
    add     %r11, %r8                   /* next row */
    add     %r11, %r9
    dec     %rbp
    jnz     .Lrow\@
.endm

    .globl  jacobi2d
    .type   jacobi2d, @function
jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r13                  /* tsteps */
    mov     %rsi, %r14                  /* n */

    test    %r13, %r13
    jle     .Ldone

    mov     %r14, %r15
    sub     $2, %r15                    /* n-2 interior count (>= 1) */
    jle     .Ldone

    mov     %r14, %r11
    shl     $3, %r11                    /* stride = n*8 bytes */
    mov     %r11, %r12
    neg     %r12                        /* -stride */

    vbroadcastsd .LC02(%rip), %ymm15

    .align 16
.Ltstep:
    /* ---- phase 1: A -> B ---- */
    lea     8(%rdx,%r11,1), %r8         /* &A[1*n + 1] */
    lea     8(%rcx,%r11,1), %r9         /* &B[1*n + 1] */
    STENCIL

    /* ---- phase 2: B -> A ---- */
    lea     8(%rcx,%r11,1), %r8         /* &B[1*n + 1] */
    lea     8(%rdx,%r11,1), %r9         /* &A[1*n + 1] */
    STENCIL

    dec     %r13
    jnz     .Ltstep

    vzeroupper
.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
