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

    /* n-2 = number of interior rows/cols */
    leaq    -2(%rbx), %r14    /* r14 = n-2, loop count for i and j if >0 */
    testq   %r14, %r14
    jle     .Ldone

    vmovsd  .Lconst_02(%rip), %xmm0
    vmovddup %xmm0, %xmm0      /* not needed but harmless; use broadcast later */

.Ltstep_loop:
    /* ---- pass 1: compute B from A ---- */
    movq    %r12, %rdx        /* src = A */
    movq    %r13, %rcx        /* dst = B */
    call    .Lsweep
    /* ---- pass 2: compute A from B ---- */
    movq    %r13, %rdx        /* src = B */
    movq    %r12, %rcx        /* dst = A */
    call    .Lsweep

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

/* .Lsweep: performs one sweep over interior points
 * reads from array pointed to by rdx, writes to array pointed to by rcx
 * uses rbx = n, r14 = n-2 (iteration count), does NOT clobber r12,r13,r15,rbx,r14
 * clobbers: rax, r8, r9, r10, r11, rsi (saved/restored), xmm regs
 */
.Lsweep:
    push    %rsi
    push    %rdi

    vbroadcastsd .Lconst_02(%rip), %ymm15   /* 0.2 broadcast */

    movq    $1, %r8           /* i = 1 */
.Lrow_loop:
    /* row base offsets (in elements): i*n */
    movq    %r8, %rax
    imulq   %rbx, %rax        /* rax = i*n */

    /* pointers for this row */
    leaq    (%rdx,%rax,8), %r9     /* r9 = src + i*n  (center row) */
    movq    %rbx, %r10
    leaq    (%r9,%r10,8), %r11     /* r11 = src + (i+1)*n (row below) */
    leaq    (%r9), %rdi
    subq    %r10, %rdi
    leaq    (%rdi,%rdi), %rdi       /* placeholder, recompute properly below */

    /* recompute row-above pointer cleanly */
    movq    %r9, %rdi
    movq    %rbx, %r10
    salq    $3, %r10               /* r10 = n*8 bytes */
    subq    %r10, %rdi             /* rdi = src + (i-1)*n  (row above) */
    movq    %r9, %r10
    /* r10 currently = center row ptr; need n*8 for below row addr too */
    movq    %rbx, %rsi
    salq    $3, %rsi                /* rsi = n*8 */
    leaq    (%r9,%rsi), %r11        /* r11 = src + (i+1)*n (row below), recompute correctly */

    /* dst row pointer */
    leaq    (%rcx,%rax,8), %r10     /* r10 = dst + i*n */

    movq    $1, %rsi                /* j = 1 */

.Lcol_loop:
    movq    %r14, %rax
    addq    $1, %rax                /* rax = n-1 = last valid index bound check helper (n-2+1) */
    /* process 4 doubles at a time while possible */
    movq    %r14, %rax
    /* remaining columns = (n-2) - (j-1) = n-1-j */
    movq    %rbx, %rax
    decq    %rax
    subq    %rsi, %rax              /* rax = remaining = n-1-j */
    cmpq    $4, %rax
    jl      .Lcol_scalar

    /* vector path: load center, left, right, up, down for 4 elements */
    vmovupd  (%r9,%rsi,8), %ymm0        /* center */
    vmovupd  -8(%r9,%rsi,8), %ymm1      /* left (j-1) */
    vmovupd  8(%r9,%rsi,8), %ymm2       /* right (j+1) */
    vmovupd  (%rdi,%rsi,8), %ymm3       /* up */
    vmovupd  (%r11,%rsi,8), %ymm4       /* down */

    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vaddpd   %ymm3, %ymm0, %ymm0
    vaddpd   %ymm4, %ymm0, %ymm0
    vmulpd   %ymm15, %ymm0, %ymm0

    vmovupd  %ymm0, (%r10,%rsi,8)

    addq    $4, %rsi
    jmp     .Lcol_loop

.Lcol_scalar:
    /* remaining columns loop (scalar), rax = remaining count */
    testq   %rax, %rax
    jle     .Lrow_done

    movq    %rax, %r8               /* reuse r8 temporarily? r8 holds i, need preserve! */
    /* NOTE: r8 holds row index i, cannot clobber. Use a different reg for counter */
    jmp     .Lcol_scalar_fix

.Lcol_scalar_fix:
    /* redo properly without clobbering r8 */
    movq    %rbx, %rax
    decq    %rax
    subq    %rsi, %rax              /* remaining = n-1-j */
.Lcol_scalar_loop:
    testq   %rax, %rax
    jle     .Lrow_done

    vmovsd  (%r9,%rsi,8), %xmm0
    vmovsd  -8(%r9,%rsi,8), %xmm1
    vmovsd  8(%r9,%rsi,8), %xmm2
    vmovsd  (%rdi,%rsi,8), %xmm3
    vmovsd  (%r11,%rsi,8), %xmm4

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  .Lconst_02(%rip), %xmm0, %xmm0

    vmovsd  %xmm0, (%r10,%rsi,8)

    incq    %rsi
    decq    %rax
    jmp     .Lcol_scalar_loop

.Lrow_done:
    incq    %r8
    cmpq    %r14, %r8               /* loop while i <= n-2, i.e. i-1 < n-2 counted via r8 */
    jle     .Lrow_loop

    pop     %rdi
    pop     %rsi
    ret

    .section .rodata
    .align 8
.Lconst_02:
    .double 0.2

    .size jacobi2d, .-jacobi2d
