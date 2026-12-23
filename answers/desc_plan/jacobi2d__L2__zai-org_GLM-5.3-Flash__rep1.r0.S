/* jacobi2d - 5-point Jacobi stencil, two half-steps per time step.
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 * AT&T syntax, System V x86-64, GNU assembler. Uses AVX (no AVX-512).
 */

    .text
    .globl  jacobi2d
    .p2align 4

/* PHASE src, dst: one full stencil sweep over the interior.
 * dst(i,j) = 0.2 * (src(i,j) + src(i,j-1) + src(i,j+1) + src(i+1,j) + src(i-1,j))
 * for all 1 <= i,j <= n-2.
 *
 * Register usage expected on entry / inside:
 *   \src, \dst     - matrix base pointers (callee-saved regs)
 *   %r13           - row stride in bytes = 8*n
 *   %r11           - negated row stride = -8*n
 *   %r12           - c = n-2 (interior row/col count)
 *   %r14           - nv = c >> 2 (vector iterations per row)
 *   %r15           - nr = c & 3 (scalar tail elements per row)
 *   %ymm5/%xmm5    - broadcast 0.2 constant (xmm5 low lane = 0.2)
 * Scratch: %r8 src row ptr, %r9 dst row ptr, %r10 row counter,
 *          %rdx src cursor, %rsi dst cursor, %rcx vec counter, %rax tail counter.
 */
    .macro PHASE src, dst
    lea    8(\src, %r13), %r8          /* first interior row of src */
    lea    8(\dst, %r13), %r9          /* first interior row of dst */
    mov    %r12, %r10
    test   %r10, %r10
    je     .Lrowend\@
.Lrow\@:
    mov    %r8, %rdx
    mov    %r9, %rsi
    mov    %r14, %rcx
    test   %rcx, %rcx
    je     .Lvtail\@
.Lvec\@:
    vmovupd (%rdx), %ymm0              /* center    j .. j+3   */
    vmovupd -8(%rdx), %ymm1            /* left      j-1 .. j+2 */
    vmovupd 8(%rdx), %ymm2             /* right     j+1 .. j+4 */
    vmovupd (%rdx, %r11), %ymm3        /* up row    (i-1,j..)  */
    vmovupd (%rdx, %r13), %ymm4        /* down row  (i+1,j..)  */
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    add    $32, %rdx
    add    $32, %rsi
    dec    %rcx
    jnz    .Lvec\@
.Lvtail\@:
    mov    %r15, %rax
    test   %rax, %rax
    je     .Lrowinc\@
.Ltail\@:
    movsd  (%rdx), %xmm0               /* center */
    movsd  -8(%rdx), %xmm1             /* left   */
    movsd  8(%rdx), %xmm2              /* right  */
    movsd  (%rdx, %r11), %xmm3         /* up     */
    movsd  (%rdx, %r13), %xmm4         /* down   */
    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    addsd  %xmm3, %xmm0
    addsd  %xmm4, %xmm0
    mulsd  %xmm5, %xmm0
    movsd  %xmm0, (%rsi)
    add    $8, %rdx
    add    $8, %rsi
    dec    %rax
    jnz    .Ltail\@
.Lrowinc\@:
    add    %r13, %r8
    add    %r13, %r9
    dec    %r10
    jnz    .Lrow\@
.Lrowend\@:
    .endm

jacobi2d:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdx, %rbx                  /* rbx = A */
    mov    %rcx, %rbp                  /* rbp = B */
    mov    %rsi, %r13
    shl    $3, %r13                    /* stride = 8*n */
    mov    %r13, %r11
    neg    %r11                        /* -stride */
    mov    %rsi, %r12
    sub    $2, %r12                    /* c = n - 2 */
    mov    %r12, %r14
    shr    $2, %r14                    /* nv = c / 4 */
    mov    %r12, %r15
    and    $3, %r15                    /* nr = c % 4 */
    vbroadcastsd .LC0(%rip), %ymm5     /* ymm5 = 0.2 (xmm5 low lane too) */

    test   %rdi, %rdi
    je     .Ldone
.Ltstep:
    PHASE  %rbx, %rbp                  /* A -> B */
    PHASE  %rbp, %rbx                  /* B -> A */
    dec    %rdi
    jnz    .Ltstep
.Ldone:
    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    .section .rodata
    .align 32
.LC0:
    .double 0.2
    .section .text
