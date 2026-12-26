/* jacobi2d.S
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * SysV x86-64 ABI:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 */

    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r15          /* r15 = tsteps */
    movq    %rsi, %r14          /* r14 = n */
    movq    %rdx, %r12          /* r12 = A */
    movq    %rcx, %r13          /* r13 = B */

    /* if n-2 < 1 (i.e. n < 3) there's nothing to do; spec says n>=3 always */
    cmpq    $1, %r15
    jl      .Ldone

    movq    $0.2, %rax          /* dummy, unused path */

    /* load constant 0.2 into xmm15 (broadcast) */
    movsd   .Lconst_02(%rip), %xmm15
    vbroadcastsd .Lconst_02(%rip), %ymm14   /* ymm14 = {0.2,0.2,0.2,0.2} */

    xorq    %rbx, %rbx          /* rbx = t, loop counter over tsteps */

.Ltime_loop:
    cmpq    %r15, %rbx
    jge     .Ldone

    /* ---- Step 1: compute B from A, interior i=1..n-2, j=1..n-2 ---- */
    movq    $1, %r8             /* r8 = i */
.Lrow_loop_AtoB:
    movq    %r14, %r9
    subq    $1, %r9             /* r9 = n-1 */
    cmpq    %r9, %r8
    jge     .Lrows_done_AtoB

    /* compute row base pointers:
       row i:     A + i*n
       row i-1:   A + (i-1)*n
       row i+1:   A + (i+1)*n
       dest row:  B + i*n
    */
    movq    %r8, %rax
    imulq   %r14, %rax          /* rax = i*n */
    leaq    (%r12,%rax,8), %r10 /* r10 = &A[i*n]      current row */
    leaq    (%r13,%rax,8), %r11 /* r11 = &B[i*n]      dest row */

    movq    %r10, %rbp
    subq    $8, %rbp
    imulq   $0, %rbp, %rbp      /* no-op placeholder to keep rbp usage clear */

    /* row above: A + (i-1)*n = r10 - n*8 */
    movq    %r14, %rdx
    shlq    $3, %rdx            /* rdx = n*8 (row stride in bytes) */
    movq    %r10, %rcx
    subq    %rdx, %rcx          /* rcx = &A[(i-1)*n]  row above */
    movq    %r10, %rax
    addq    %rdx, %rax          /* rax = &A[(i+1)*n]  row below */

    /* j loop from 1 to n-2 (inclusive), vectorized 4 doubles at a time */
    movq    $1, %r9
.Lcol_loop_AtoB:
    movq    %r14, %rsi
    subq    $1, %rsi            /* rsi = n-1 (exclusive upper bound) */
    movq    %rsi, %rdi
    subq    %r9, %rdi           /* rdi = remaining = (n-1) - j */
    cmpq    $4, %rdi
    jl      .Lcol_scalar_AtoB

    /* load center A[i][j..j+3] */
    vmovupd (%r10,%r9,8), %ymm0
    /* left: A[i][j-1 .. j+2] */
    leaq    -8(%r10,%r9,8), %rdx
    vmovupd (%rdx), %ymm1
    /* right: A[i][j+1 .. j+4] */
    leaq    8(%r10,%r9,8), %rdx
    vmovupd (%rdx), %ymm2
    /* up: A[i-1][j..j+3] */
    vmovupd (%rcx,%r9,8), %ymm3
    /* down: A[i+1][j..j+3] */
    vmovupd (%rax,%r9,8), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0

    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    jmp     .Lcol_loop_AtoB

.Lcol_scalar_AtoB:
    movq    %r14, %rsi
    subq    $1, %rsi
    cmpq    %rsi, %r9
    jge     .Lcol_done_AtoB

    movsd   (%r10,%r9,8), %xmm0      /* center */
    movsd   -8(%r10,%r9,8), %xmm1    /* left */
    addsd   %xmm1, %xmm0
    movsd   8(%r10,%r9,8), %xmm1     /* right */
    addsd   %xmm1, %xmm0
    movsd   (%rcx,%r9,8), %xmm1      /* up */
    addsd   %xmm1, %xmm0
    movsd   (%rax,%r9,8), %xmm1      /* down */
    addsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r11,%r9,8)

    incq    %r9
    jmp     .Lcol_scalar_AtoB

.Lcol_done_AtoB:
    incq    %r8
    jmp     .Lrow_loop_AtoB

.Lrows_done_AtoB:

    /* ---- Step 2: compute A from B, interior i=1..n-2, j=1..n-2 ---- */
    movq    $1, %r8
.Lrow_loop_BtoA:
    movq    %r14, %r9
    subq    $1, %r9
    cmpq    %r9, %r8
    jge     .Lrows_done_BtoA

    movq    %r8, %rax
    imulq   %r14, %rax
    leaq    (%r13,%rax,8), %r10 /* r10 = &B[i*n] current row */
    leaq    (%r12,%rax,8), %r11 /* r11 = &A[i*n] dest row */

    movq    %r14, %rdx
    shlq    $3, %rdx
    movq    %r10, %rcx
    subq    %rdx, %rcx          /* rcx = &B[(i-1)*n] */
    movq    %r10, %rax
    addq    %rdx, %rax          /* rax = &B[(i+1)*n] */

    movq    $1, %r9
.Lcol_loop_BtoA:
    movq    %r14, %rsi
    subq    $1, %rsi
    movq    %rsi, %rdi
    subq    %r9, %rdi
    cmpq    $4, %rdi
    jl      .Lcol_scalar_BtoA

    vmovupd (%r10,%r9,8), %ymm0
    leaq    -8(%r10,%r9,8), %rdx
    vmovupd (%rdx), %ymm1
    leaq    8(%r10,%r9,8), %rdx
    vmovupd (%rdx), %ymm2
    vmovupd (%rcx,%r9,8), %ymm3
    vmovupd (%rax,%r9,8), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0

    vmovupd %ymm0, (%r11,%r9,8)

    addq    $4, %r9
    jmp     .Lcol_loop_BtoA

.Lcol_scalar_BtoA:
    movq    %r14, %rsi
    subq    $1, %rsi
    cmpq    %rsi, %r9
    jge     .Lcol_done_BtoA

    movsd   (%r10,%r9,8), %xmm0
    movsd   -8(%r10,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%r10,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%rcx,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%rax,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r11,%r9,8)

    incq    %r9
    jmp     .Lcol_scalar_BtoA

.Lcol_done_BtoA:
    incq    %r8
    jmp     .Lrow_loop_BtoA

.Lrows_done_BtoA:

    incq    %rbx
    jmp     .Ltime_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lconst_02:
    .double 0.2
