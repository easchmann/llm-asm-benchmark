/* void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * SysV AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B
 *
 * Jacobi 2D stencil, tsteps iterations, interior points [1, n-2].
 */

    .text
    .globl jacobi2d
    .type jacobi2d,@function

jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    cmpq    $1, %rdi
    jl      .Ldone_all

    movq    %rsi, %r15      /* r15 = n */
    movq    %rdx, %r13      /* r13 = A */
    movq    %rcx, %r14      /* r14 = B */

    /* last = n-2 ; if last < 1, no interior points, nothing to do */
    movq    %r15, %rax
    subq    $2, %rax
    cmpq    $1, %rax
    jl      .Ldone_all

    movq    %rax, %r12      /* r12 = last valid index (n-2) for both i and j */

    movq    %rdi, %rbp      /* rbp = tsteps counter */

    leaq    .Lconst_02(%rip), %rax
    vbroadcastsd (%rax), %ymm15
    vmovsd  .Lconst_02(%rip), %xmm14   /* scalar 0.2 for remainder */

.Lstep_loop:
    cmpq    $0, %rbp
    jle     .Ldone_all

    /* ---- Pass 1: compute B from A ---- */
    movq    %r13, %rdx      /* src = A */
    movq    %r14, %rcx      /* dst = B */
    movq    $1, %r9         /* i = 1 */
.Lrow_loop1:
    cmpq    %r12, %r9
    jg      .Lsweep1_done

    movq    %r9, %r10
    imulq   %r15, %r10
    leaq    (%rdx,%r10,8), %r11     /* r11 = cur_row */

    movq    %r15, %rbx
    shlq    $3, %rbx                /* rbx = n*8 */

    leaq    (%r11,%rbx), %r8        /* r8 = down_row (temp use) */
    movq    %r11, %rax
    subq    %rbx, %rax              /* rax = up_row (temp use) */

    pushq   %r8                     /* save down_row */
    pushq   %rax                    /* save up_row */

    movq    %r9, %rbx
    imulq   %r15, %rbx
    leaq    (%rcx,%rbx,8), %rbx     /* rbx = dst_row */

    movq    $1, %r8          /* j = 1 (overwrites saved copy on stack, that's fine) */

.Lcol_loop4_1:
    movq    (%rsp), %rax             /* up_row */
    movq    8(%rsp), %rdi            /* down_row  (careful: rdi is tsteps? no longer needed) */

    movq    %r8, %rsi
    addq    $3, %rsi
    cmpq    %r12, %rsi
    jg      .Lcol_scalar_1

    vmovupd (%r11,%r8,8), %ymm0        /* center */
    vmovupd -8(%r11,%r8,8), %ymm1      /* left */
    vmovupd 8(%r11,%r8,8), %ymm2       /* right */
    vmovupd (%rax,%r8,8), %ymm3        /* up */
    vmovupd (%rdi,%r8,8), %ymm4        /* down */

    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%rbx,%r8,8)

    addq    $4, %r8
    jmp     .Lcol_loop4_1

.Lcol_scalar_1:
    cmpq    %r12, %r8
    jg      .Lrow_next_1

    vmovsd  (%r11,%r8,8), %xmm0        /* center */
    vmovsd  -8(%r11,%r8,8), %xmm1      /* left */
    vmovsd  8(%r11,%r8,8), %xmm2       /* right */
    vmovsd  (%rax,%r8,8), %xmm3        /* up */
    vmovsd  (%rdi,%r8,8), %xmm4        /* down */

    vaddsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0

    vmovsd  %xmm0, (%rbx,%r8,8)

    incq    %r8
    jmp     .Lcol_scalar_1

.Lrow_next_1:
    addq    $16, %rsp        /* discard saved up_row/down_row */
    incq    %r9
    jmp     .Lrow_loop1

.Lsweep1_done:

    /* ---- Pass 2: compute A from B ---- */
    movq    %r14, %rdx      /* src = B */
    movq    %r13, %rcx      /* dst = A */
    movq    $1, %r9         /* i = 1 */
.Lrow_loop2:
    cmpq    %r12, %r9
    jg      .Lsweep2_done

    movq    %r9, %r10
    imulq   %r15, %r10
    leaq    (%rdx,%r10,8), %r11     /* r11 = cur_row */

    movq    %r15, %rbx
    shlq    $3, %rbx                /* rbx = n*8 */

    leaq    (%r11,%rbx), %r8        /* r8 = down_row (temp use) */
    movq    %r11, %rax
    subq    %rbx, %rax              /* rax = up_row (temp use) */

    pushq   %r8                     /* save down_row */
    pushq   %rax                    /* save up_row */

    movq    %r9, %rbx
    imulq   %r15, %rbx
    leaq    (%rcx,%rbx,8), %rbx     /* rbx = dst_row */

    movq    $1, %r8          /* j = 1 */

.Lcol_loop4_2:
    movq    (%rsp), %rax             /* up_row */
    movq    8(%rsp), %rdi            /* down_row */

    movq    %r8, %rsi
    addq    $3, %rsi
    cmpq    %r12, %rsi
    jg      .Lcol_scalar_2

    vmovupd (%r11,%r8,8), %ymm0        /* center */
    vmovupd -8(%r11,%r8,8), %ymm1      /* left */
    vmovupd 8(%r11,%r8,8), %ymm2       /* right */
    vmovupd (%rax,%r8,8), %ymm3        /* up */
    vmovupd (%rdi,%r8,8), %ymm4        /* down */

    vaddpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0

    vmovupd %ymm0, (%rbx,%r8,8)

    addq    $4, %r8
    jmp     .Lcol_loop4_2

.Lcol_scalar_2:
    cmpq    %r12, %r8
    jg      .Lrow_next_2

    vmovsd  (%r11,%r8,8), %xmm0        /* center */
    vmovsd  -8(%r11,%r8,8), %xmm1      /* left */
    vmovsd  8(%r11,%r8,8), %xmm2       /* right */
    vmovsd  (%rax,%r8,8), %xmm3        /* up */
    vmovsd  (%rdi,%r8,8), %xmm4        /* down */

    vaddsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0

    vmovsd  %xmm0, (%rbx,%r8,8)

    incq    %r8
    jmp     .Lcol_scalar_2

.Lrow_next_2:
    addq    $16, %rsp        /* discard saved up_row/down_row */
    incq    %r9
    jmp     .Lrow_loop2

.Lsweep2_done:
    decq    %rbp
    jmp     .Lstep_loop

.Ldone_all:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

.section .rodata
.align 8
.Lconst_02:
    .double 0.2
