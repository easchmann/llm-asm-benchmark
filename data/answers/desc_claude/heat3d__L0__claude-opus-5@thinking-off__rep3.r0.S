/* heat3d: 3-D 7-point Jacobi-style stencil, double precision
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * The k (innermost) loop is vectorized 4-wide with AVX; the
 * operation order matches the reference C code exactly, so the
 * results are bit-identical.
 */

    .section .rodata
    .align 32
.LC_eighth:
    .double 0.125
    .double 0.125
    .double 0.125
    .double 0.125
    .align 32
.LC_two:
    .double 2.0
    .double 2.0
    .double 2.0
    .double 2.0

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $112, %rsp

    cmpq    $3, %rsi
    jl      .Lret
    testq   %rdi, %rdi
    jle     .Lret

    movq    %rdi, -48(%rbp)         /* remaining timesteps           */
    movq    %rdx, -72(%rbp)         /* A                             */
    movq    %rcx, -80(%rbp)         /* B                             */

    movq    %rsi, %r13
    shlq    $3, %r13                /* n8  = n*8                     */
    movq    %rsi, %rax
    imulq   %rsi, %rax
    movq    %rax, %r12
    shlq    $3, %r12                /* nn8 = n*n*8                   */
    leaq    -2(%rsi), %r14          /* m   = n-2 (trip count)        */

    movq    %r14, %rax
    shrq    $2, %rax
    movq    %rax, -88(%rbp)         /* vcnt = m/4                    */
    movq    %r14, %rax
    andq    $3, %rax
    movq    %rax, -96(%rbp)         /* tcnt = m%4                    */

    movq    %r14, %rax
    imulq   %r13, %rax              /* m*n8                          */
    movq    %r12, %rbx
    subq    %rax, %rbx
    movq    %rbx, -104(%rbp)        /* delta_i = nn8 - m*n8          */

    vmovapd .LC_eighth(%rip), %ymm14
    vmovapd .LC_two(%rip), %ymm15

/* ------------------------- time loop ------------------------- */
.Ltstep:
    movq    -72(%rbp), %r8          /* src = A                       */
    movq    -80(%rbp), %r9          /* dst = B                       */
    movq    $0, -64(%rbp)           /* phase = 0                     */

/* ---------- one sweep: dst[interior] = stencil(src) ---------- */
.Lsweep:
    leaq    8(%r12,%r13), %r15      /* byte offset of element (1,1,1)*/
    movq    %r14, %rsi              /* i counter                     */
.Li:
    movq    %r14, %rdi              /* j counter                     */
.Lj:
    leaq    (%r8,%r15), %rax        /* &src(i,j,1)                   */
    leaq    (%r9,%r15), %rbx        /* &dst(i,j,1)                   */
    movq    %rax, %r10
    subq    %r12, %r10              /* &src(i-1,j,1)                 */
    movq    %rax, %r11
    subq    %r13, %r11              /* &src(i,j-1,1)                 */

    movq    -88(%rbp), %rdx
    testq   %rdx, %rdx
    je      .Ltailchk
.Lvec:
    vmovupd (%rax), %ymm0           /* c                             */
    vmulpd  %ymm15, %ymm0, %ymm1    /* 2*c                           */
    vmovupd (%rax,%r12), %ymm2      /* i+1                           */
    vsubpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r10), %ymm2, %ymm2    /* + i-1                         */
    vmulpd  %ymm14, %ymm2, %ymm2    /* * 0.125                       */
    vmovupd (%rax,%r13), %ymm3      /* j+1                           */
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r11), %ymm3, %ymm3    /* + j-1                         */
    vmulpd  %ymm14, %ymm3, %ymm3
    vmovupd 8(%rax), %ymm4          /* k+1                           */
    vsubpd  %ymm1, %ymm4, %ymm4
    vaddpd  -8(%rax), %ymm4, %ymm4  /* + k-1                         */
    vmulpd  %ymm14, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx)
    addq    $32, %rax
    addq    $32, %r10
    addq    $32, %r11
    addq    $32, %rbx
    decq    %rdx
    jne     .Lvec

.Ltailchk:
    movq    -96(%rbp), %rcx
    testq   %rcx, %rcx
    je      .Lrowend
.Lscal:
    vmovsd  (%rax), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm1
    vmovsd  (%rax,%r12), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r10), %xmm2, %xmm2
    vmulsd  %xmm14, %xmm2, %xmm2
    vmovsd  (%rax,%r13), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r11), %xmm3, %xmm3
    vmulsd  %xmm14, %xmm3, %xmm3
    vmovsd  8(%rax), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4
    vaddsd  -8(%rax), %xmm4, %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx)
    addq    $8, %rax
    addq    $8, %r10
    addq    $8, %r11
    addq    $8, %rbx
    decq    %rcx
    jne     .Lscal

.Lrowend:
    addq    %r13, %r15              /* next j row                    */
    decq    %rdi
    jne     .Lj
    addq    -104(%rbp), %r15        /* next i plane                  */
    decq    %rsi
    jne     .Li

    cmpq    $0, -64(%rbp)
    jne     .Lnextt
    movq    $1, -64(%rbp)
    xchgq   %r8, %r9                /* second sweep: B -> A          */
    jmp     .Lsweep

.Lnextt:
    decq    -48(%rbp)
    jne     .Ltstep

.Lret:
    vzeroupper
    addq    $112, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
