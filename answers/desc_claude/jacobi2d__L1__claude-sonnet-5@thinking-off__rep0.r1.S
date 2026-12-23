/* jacobi2d.S
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * SysV AMD64 calling convention:
 *   rdi = tsteps
 *   rsi = n
 *   rdx = A
 *   rcx = B
 */

    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    testq   %rdi, %rdi
    jle     .Ldone

    cmpq    $3, %rsi
    jl      .Ldone

    movq    %rdi, %r15        /* tsteps */
    movq    %rsi, %rbx        /* n */
    movq    %rdx, %r12        /* A */
    movq    %rcx, %r13        /* B */

    /* n-2 = number of interior rows/cols (must be > 0) */
    leaq    -2(%rbx), %r14    /* r14 = n-2 */
    testq   %r14, %r14
    jle     .Ldone

.Ltstep_loop:
    /* ---- pass 1: compute B from A ---- */
    movq    %r12, %rdx        /* src = A */
    movq    %r13, %rcx        /* dst = B */
    call    sweep_jacobi2d
    /* ---- pass 2: compute A from B ---- */
    movq    %r13, %rdx        /* src = B */
    movq    %r12, %rcx        /* dst = A */
    call    sweep_jacobi2d

    decq    %r15
    jnz     .Ltstep_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size jacobi2d, .-jacobi2d

/* sweep_jacobi2d: performs one sweep over interior points
 * in:  rdx = src pointer, rcx = dst pointer
 * uses: rbx = n, r14 = n-2 (number of interior rows/cols)
 * does NOT clobber r12,r13,r15,rbx,r14
 * clobbers: rax, r8, r9, r10, r11, rdi, rsi, rbp, xmm/ymm regs
 */
    .type sweep_jacobi2d, @function
sweep_jacobi2d:
    push    %rbp
    push    %rsi
    push    %rdi
    push    %r9
    push    %r10
    push    %r11

    vbroadcastsd .Lconst_02(%rip), %ymm15   /* 0.2 broadcast */

    movq    %rbx, %r9
    salq    $3, %r9                 /* r9 = n*8 (row stride in bytes) */

    movq    $1, %r8                 /* i = 1 */
.Lrow_loop:
    movq    %r8, %rax
    imulq   %rbx, %rax              /* rax = i*n */
    leaq    (%rdx,%rax,8), %r10     /* r10 = src + i*n  (center row ptr) */
    movq    %r10, %r11
    subq    %r9, %r11               /* r11 = src + (i-1)*n (row above) */
    leaq    (%r10,%r9), %rdi        /* rdi = src + (i+1)*n (row below) */
    leaq    (%rcx,%rax,8), %rax     /* rax = dst + i*n  (dst row ptr) */
    movq    %rax, %rbp              /* keep dst row ptr in rbp */

    movq    $1, %rsi                /* j = 1 */

.Lcol_loop:
    /* remaining = (n-1) - j */
    movq    %rbx, %rax
    decq    %rax
    subq    %rsi, %rax
    cmpq    $4, %rax
    jl      .Lcol_scalar

    vmovupd  (%r10,%rsi,8), %ymm0        /* center */
    vmovupd  -8(%r10,%rsi,8), %ymm1      /* left (j-1) */
    vmovupd  8(%r10,%rsi,8), %ymm2       /* right (j+1) */
    vmovupd  (%r11,%rsi,8), %ymm3        /* up */
    vmovupd  (%rdi,%rsi,8), %ymm4        /* down */

    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vaddpd   %ymm3, %ymm0, %ymm0
    vaddpd   %ymm4, %ymm0, %ymm0
    vmulpd   %ymm15, %ymm0, %ymm0

    vmovupd  %ymm0, (%rbp,%rsi,8)

    addq    $4, %rsi
    jmp     .Lcol_loop

.Lcol_scalar:
    /* rax = remaining columns (n-1-j), may be <= 0 meaning done */
    testq   %rax, %rax
    jle     .Lrow_done

.Lcol_scalar_loop:
    testq   %rax, %rax
    jle     .Lrow_done

    vmovsd  (%r10,%rsi,8), %xmm0
    vmovsd  -8(%r10,%rsi,8), %xmm1
    vmovsd  8(%r10,%rsi,8), %xmm2
    vmovsd  (%r11,%rsi,8), %xmm3
    vmovsd  (%rdi,%rsi,8), %xmm4

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  .Lconst_02(%rip), %xmm0, %xmm0

    vmovsd  %xmm0, (%rbp,%rsi,8)

    incq    %rsi
    decq    %rax
    jmp     .Lcol_scalar_loop

.Lrow_done:
    incq    %r8
    cmpq    %r14, %r8               /* loop while i <= n-2 */
    jle     .Lrow_loop

    pop     %r11
    pop     %r10
    pop     %r9
    pop     %rdi
    pop     %rsi
    pop     %rbp
    ret

    .size sweep_jacobi2d, .-sweep_jacobi2d

    .section .rodata
    .align 8
.Lconst_02:
    .double 0.2
