/* call-id: 584934 */
/* double cg(long nx, long ny, long nz, long iters,
             const double *b, double *x, double *work)
   7-point Laplacian conjugate gradient, x86-64 SysV, AVX.              */

    .text
    .globl cg
    .type  cg, @function

/* -----------------------------------------------------------------
   Prologue layout:
       push rbx,r12,r13,r14,r15   (5 pushes)
       push rbp ; mov rsp,rbp     -> rbp-based frame, locals below rbp
   Incoming 7th argument (work) therefore sits at
       8(%rbp) = saved r15 ... so it is at  8*(1+5)+8 = 56(%rbp)
   Layout from rsp at entry:
       0(%rsp_entry)      = return address
       8(%rsp_entry)      = work   (7th arg)
   After pushing 5 regs + rbp, rbp = rsp_entry - 48, so
       work is at  rbp + 48 + 8 = 56(%rbp)

   Locals (all strictly below %rbp, so nothing overlaps saved regs):
     -8   nx            -72   p      = work + n
    -16   ny            -80   q      = work + 2n   (holds A*p)
    -24   nz            -88   iters
    -32   n = nx*ny*nz  -96   rr      (double)
    -40   nyz = ny*nz  -104   alpha   (double)
    -48   b            -112   pq      (double)
    -56   x            -120   rrnew   (double)
    -64   r = work     -128   spmv return address
   ----------------------------------------------------------------- */

cg:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $176, %rsp

    movq    %rdi, -8(%rbp)
    movq    %rsi, -16(%rbp)
    movq    %rdx, -24(%rbp)
    movq    %rcx, -88(%rbp)
    movq    %r8,  -48(%rbp)
    movq    %r9,  -56(%rbp)

    movq    %rsi, %rax
    imulq   %rdx, %rax
    movq    %rax, -40(%rbp)              /* nyz */
    imulq   %rdi, %rax
    movq    %rax, -32(%rbp)              /* n   */

    movq    56(%rbp), %r10               /* work (7th stack argument) */
    movq    %r10, -64(%rbp)              /* r */
    leaq    (%r10,%rax,8), %r11
    movq    %r11, -72(%rbp)              /* p */
    leaq    (%r11,%rax,8), %r11
    movq    %r11, -80(%rbp)              /* q */

/* ---------------- q = A*x ---------------- */
    movq    -56(%rbp), %rdi
    movq    -80(%rbp), %rsi
    leaq    .Lrv1(%rip), %rax
    movq    %rax, -128(%rbp)
    jmp     .Lspmv
.Lrv1:

/* ------- r = b - q ; p = r ; rr = r.r ------- */
    movq    -48(%rbp), %rdi              /* b */
    movq    -80(%rbp), %rsi              /* q */
    movq    -64(%rbp), %rdx              /* r */
    movq    -72(%rbp), %rcx              /* p */
    movq    -32(%rbp), %r8               /* n */
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
.Lr0:
    vmovsd  (%rdi,%rax,8), %xmm1
    vsubsd  (%rsi,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%rax,8)
    vmovsd  %xmm1, (%rcx,%rax,8)
    vmulsd  %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %r8, %rax
    jl      .Lr0
    vmovsd  %xmm0, -96(%rbp)

/* ---------------- CG iterations ---------------- */
    xorl    %ebx, %ebx
.Lit:
    cmpq    -88(%rbp), %rbx
    jge     .Lfin

    /* if rr == 0 the residual is already zero: further steps would
       divide by zero, and x / rr are already final.                */
    vmovsd  -96(%rbp), %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    je      .Lfin

    /* q = A*p */
    movq    -72(%rbp), %rdi
    movq    -80(%rbp), %rsi
    leaq    .Lrv2(%rip), %rax
    movq    %rax, -128(%rbp)
    jmp     .Lspmv
.Lrv2:

    /* pq = p . q */
    movq    -72(%rbp), %rdi
    movq    -80(%rbp), %rsi
    movq    -32(%rbp), %r8
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
.Ld1:
    vmovsd  (%rdi,%rax,8), %xmm1
    vmulsd  (%rsi,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %r8, %rax
    jl      .Ld1
    vmovsd  %xmm0, -112(%rbp)

    /* alpha = rr / pq */
    vmovsd  -96(%rbp), %xmm0
    vdivsd  -112(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, -104(%rbp)

    /* x += alpha*p ; r -= alpha*q ; rrnew = r.r */
    movq    -56(%rbp), %rdi              /* x */
    movq    -72(%rbp), %rsi              /* p */
    movq    -64(%rbp), %rdx              /* r */
    movq    -80(%rbp), %rcx              /* q */
    movq    -32(%rbp), %r8
    vmovsd  -104(%rbp), %xmm3
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
.Lu1:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%rdi,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rax,8)
    vmovsd  (%rcx,%rax,8), %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vmovsd  (%rdx,%rax,8), %xmm4
    vsubsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdx,%rax,8)
    vmulsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $1, %rax
    cmpq    %r8, %rax
    jl      .Lu1
    vmovsd  %xmm0, -120(%rbp)

    /* beta = rrnew / rr ; p = r + beta*p ; rr = rrnew */
    vmovsd  -120(%rbp), %xmm3
    vdivsd  -96(%rbp), %xmm3, %xmm3
    movq    -64(%rbp), %rdx
    movq    -72(%rbp), %rsi
    movq    -32(%rbp), %r8
    xorl    %eax, %eax
.Lu2:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%rdx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)
    addq    $1, %rax
    cmpq    %r8, %rax
    jl      .Lu2

    vmovsd  -120(%rbp), %xmm0
    vmovsd  %xmm0, -96(%rbp)

    addq    $1, %rbx
    jmp     .Lit

.Lfin:
    vmovsd  -96(%rbp), %xmm0
    movq    %rbp, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

/* -----------------------------------------------------------------
   .Lspmv:  out = A * in
   in  %rdi = in, %rsi = out, return address in -128(%rbp)
   clobbers rax,rcx,rdx,r8-r15,xmm0-xmm7 (not rbx, not rdi/rsi)
   ----------------------------------------------------------------- */
.Lspmv:
    movq    -8(%rbp),  %r8               /* nx  */
    movq    -16(%rbp), %r9               /* ny  */
    movq    -24(%rbp), %r10              /* nz  */
    movq    -40(%rbp), %r11              /* nyz */

    vmovsd  .Lsix(%rip), %xmm7

    xorl    %r12d, %r12d                 /* i */
.Lsi:
    xorl    %r13d, %r13d                 /* j */
.Lsj:
    /* base = i*nyz + j*nz */
    movq    %r12, %rax
    imulq   %r11, %rax
    movq    %r13, %rcx
    imulq   %r10, %rcx
    addq    %rcx, %rax

    leaq    (%rdi,%rax,8), %r14          /* pin  = in  + base */
    leaq    (%rsi,%rax,8), %r15          /* pout = out + base */

    xorl    %ecx, %ecx                   /* k */
.Lsk:
    vmovsd  (%r14,%rcx,8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0          /* 6*u(i,j,k) */

    /* i-1 */
    testq   %r12, %r12
    jle     .Lni1
    movq    %rcx, %rax
    subq    %r11, %rax
    vsubsd  (%r14,%rax,8), %xmm0, %xmm0
.Lni1:
    /* i+1 */
    leaq    1(%r12), %rax
    cmpq    %r8, %rax
    jge     .Lni2
    movq    %rcx, %rax
    addq    %r11, %rax
    vsubsd  (%r14,%rax,8), %xmm0, %xmm0
.Lni2:
    /* j-1 */
    testq   %r13, %r13
    jle     .Lnj1
    movq    %rcx, %rax
    subq    %r10, %rax
    vsubsd  (%r14,%rax,8), %xmm0, %xmm0
.Lnj1:
    /* j+1 */
    leaq    1(%r13), %rax
    cmpq    %r9, %rax
    jge     .Lnj2
    movq    %rcx, %rax
    addq    %r10, %rax
    vsubsd  (%r14,%rax,8), %xmm0, %xmm0
.Lnj2:
    /* k-1 */
    testq   %rcx, %rcx
    jle     .Lnk1
    vmovsd  -8(%r14,%rcx,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lnk1:
    /* k+1 */
    leaq    1(%rcx), %rax
    cmpq    %r10, %rax
    jge     .Lnk2
    vmovsd  8(%r14,%rcx,8), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
.Lnk2:
    vmovsd  %xmm0, (%r15,%rcx,8)

    addq    $1, %rcx
    cmpq    %r10, %rcx
    jl      .Lsk

    addq    $1, %r13
    cmpq    %r9, %r13
    jl      .Lsj

    addq    $1, %r12
    cmpq    %r8, %r12
    jl      .Lsi

    movq    -128(%rbp), %rax
    jmp     *%rax

    .size cg, .-cg

    .section .rodata
    .align 8
.Lsix:
    .double 6.0
