/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Unpreconditioned conjugate gradient for the 3D 7-point Laplacian on an
 * nx x ny x nz grid.  work is split into three n-element scratch arrays
 * (n = nx*ny*nz):  r = work[0..n),  p = work[n..2n),  Ap = work[2n..3n).
 *
 * The stencil is applied with a scalar sweep walking the arrays linearly;
 * the neighbour offsets are -1/+1 (k), -nz/+nz (j) and -ny*nz/+ny*nz (i)
 * elements; boundary neighbours are simply skipped.  All dot products and
 * axpy/updates are plain sequential scalar double loops.
 *
 * Registers inside cg:  r10 = work, r12 = n, r13 = nz, r14 = ny*nz,
 * r15 = iterations left, rbx = b, rbp = x.
 * xmm5 = current r.r.
 * Stack slots: 0:nx 8:ny 16:ny-1 24:nx-1 32:nz-1 ; 7th arg (work) at 128(%rsp).
 *
 * NOTE (bugfix vs previous version): beta = rrNew/rr destroys rrNew as
 * computed by the div; the running r.r must be re-saved from the un-divided
 * value, so rrNew is first copied to xmm1 and beta lands there while xmm5
 * is loaded with the true new r.r.
 */
    .text
    .globl cg
    .type  cg,@function

/* ----------------------------------------------------------------
 * STENCIL: dst (rsi) = Laplacian of src (rdi); rsi += 8n, rdi += 8n.
 * Requires: r12 = n, r13 = nz, r14 = ny*nz and stack slots as above.
 * Clobbers: rcx, rdx, rdi, rsi, r8, r9, r11, xmm0, xmm1.
 * ---------------------------------------------------------------- */
.macro STENCIL
    mov    %r13, %r11
    shl    $3, %r11
    neg    %r11                 /* r11 = -8*nz     (j-1 byte offset) */
    mov    %r14, %rdx
    shl    $3, %rdx
    neg    %rdx                 /* rdx = -8*ny*nz  (i-1 byte offset) */
    xor    %r9d, %r9d           /* i = 0 */
1:
    xor    %r8d, %r8d           /* j = 0 */
2:
    xor    %ecx, %ecx           /* k = 0 */
3:
    vmovsd (%rdi), %xmm0
    vmulsd .LC6(%rip), %xmm0, %xmm0        /* 6*u */
    test   %rcx, %rcx           /* k == 0 ? */
    je     4f
    vmovsd -8(%rdi), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
4:
    cmp    32(%rsp), %rcx       /* k == nz-1 ? */
    je     5f
    vmovsd 8(%rdi), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
5:
    test   %r8, %r8             /* j == 0 ? */
    je     6f
    vmovsd (%rdi,%r11), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
6:
    cmp    16(%rsp), %r8        /* j == ny-1 ? */
    je     7f
    vmovsd (%rdi,%r13,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
7:
    test   %r9, %r9             /* i == 0 ? */
    je     8f
    vmovsd (%rdi,%rdx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
8:
    cmp    24(%rsp), %r9        /* i == nx-1 ? */
    je     9f
    vmovsd (%rdi,%r14,8), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
9:
    vmovsd %xmm0, (%rsi)
    add    $8, %rdi
    add    $8, %rsi
    inc    %rcx
    cmp    %r13, %rcx           /* k < nz ? */
    jb     3b
    inc    %r8
    cmp    8(%rsp), %r8         /* j < ny ? */
    jb     2b
    inc    %r9
    cmp    0(%rsp), %r9         /* i < nx ? */
    jb     1b
.endm

/* DOT1: xmm0 = sum u[i]^2 for u = [rdi..rdi+8n).  Clobbers rcx, rdi, xmm0, xmm1. */
.macro DOT1
    vxorpd %xmm0, %xmm0, %xmm0
    mov    %r12, %rcx
20:
    vmovsd (%rdi), %xmm1
    vmulsd %xmm1, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add    $8, %rdi
    dec    %rcx
    jne    20b
.endm

/* DOT2: xmm0 = sum a[i]*b[i], a = [rdi), b = [rsi).  Clobbers rcx, rdi, rsi, xmm0, xmm1. */
.macro DOT2
    vxorpd %xmm0, %xmm0, %xmm0
    mov    %r12, %rcx
21:
    vmovsd (%rdi), %xmm1
    vmulsd (%rsi), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    add    $8, %rdi
    add    $8, %rsi
    dec    %rcx
    jne    21b
.endm

    .p2align 4
cg:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $72, %rsp

    /* ---- scalars, sizes, saved pointers ---- */
    mov    %rdx, %r13                   /* nz */
    mov    %rsi, %r14
    imul   %rdx, %r14                   /* ny*nz */
    mov    %rdi, %rax
    imul   %rsi, %rax
    imul   %rdx, %rax
    mov    %rax, %r12                   /* n = nx*ny*nz */
    mov    %rcx, %r15                   /* iters */
    mov    %rdi, 0(%rsp)                /* nx */
    mov    %rsi, 8(%rsp)                /* ny */
    lea    -1(%rdi), %rax
    mov    %rax, 24(%rsp)               /* nx-1 */
    lea    -1(%rsi), %rax
    mov    %rax, 16(%rsp)               /* ny-1 */
    lea    -1(%rdx), %rax
    mov    %rax, 32(%rsp)               /* nz-1 */
    mov    %r8, %rbx                    /* b */
    mov    %r9, %rbp                    /* x */
    mov    128(%rsp), %r10              /* work */

    /* ---- work[0..n) = A x ---- */
    mov    %rbp, %rdi                   /* src = x */
    mov    %r10, %rsi                   /* dst = work */
    STENCIL

    /* ---- r = b - A x   (in place at work[0..n)) ---- */
    mov    %rbx, %rdi                   /* b */
    mov    %r10, %rsi                   /* A x */
    mov    %r12, %rcx
.Lsub:
    vmovsd (%rdi), %xmm0
    vsubsd (%rsi), %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
    add    $8, %rdi
    add    $8, %rsi
    dec    %rcx
    jne    .Lsub

    /* ---- p = r ---- */
    lea    (%r10,%r12,8), %rdi          /* p = work + n */
    mov    %r10, %rsi                   /* r */
    mov    %r12, %rcx
    rep movsq

    /* ---- rr = r . r ---- */
    mov    %r10, %rdi
    DOT1
    vmovapd %xmm0, %xmm5                /* xmm5 = current r.r */

    test   %r15, %r15
    je     .Ldone                       /* iters == 0: return initial r.r */

    /* ================= CG iteration loop ================= */
.Liter:
    /* Ap = A p  ->  work[2n..3n) */
    lea    (%r10,%r12,8), %rdi          /* p */
    lea    (%rdi,%r12,8), %rsi          /* Ap */
    STENCIL

    /* pAp = p . Ap  (breakdown guard) */
    lea    (%r10,%r12,8), %rdi
    lea    (%rdi,%r12,8), %rsi
    DOT2
    vxorpd %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    je     .Learly                      /* pAp == 0: stop */

    /* alpha = rr / pAp */
    vdivsd %xmm0, %xmm5, %xmm0

    /* x += alpha*p ;  r -= alpha*Ap */
    mov    %rbp, %rdi                   /* x */
    lea    (%r10,%r12,8), %rsi          /* p */
    mov    %r10, %r8                    /* r */
    lea    (%r10,%r12,8), %r11
    lea    (%r11,%r12,8), %r11          /* Ap */
    mov    %r12, %rcx
.Laxpy:
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1          /* alpha*p */
    vmovsd (%rdi), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi)
    vmovsd (%r11), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3          /* alpha*Ap */
    vmovsd (%r8), %xmm2
    vsubsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%r8)
    add    $8, %rdi
    add    $8, %rsi
    add    $8, %r8
    add    $8, %r11
    dec    %rcx
    jne    .Laxpy

    /* rrNew = r . r */
    mov    %r10, %rdi
    DOT1                                /* xmm0 = rrNew */

    /* last iteration?  (x and r are final; return rrNew) */
    dec    %r15
    je     .Ldone

    /* beta = rrNew / rr (old) ;  rr = rrNew
     * Keep rrNew intact first: copy it to xmm1, divide there for beta,
     * and only then load xmm5 with the *undivided* new r.r. */
    vmovapd %xmm0, %xmm1
    vdivsd %xmm5, %xmm1, %xmm1          /* xmm1 = beta = rrNew/rr */
    vmovapd %xmm0, %xmm5                /* xmm5 = rrNew (new current r.r) */

    /* p = r + beta*p */
    lea    (%r10,%r12,8), %rdi          /* p (dst) */
    mov    %r10, %rsi                   /* r (src) */
    mov    %r12, %rcx
.Lpup:
    vmovsd (%rsi), %xmm2
    vmovsd (%rdi), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3          /* beta*p */
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rdi)
    add    $8, %rdi
    add    $8, %rsi
    dec    %rcx
    jne    .Lpup

    jmp    .Liter

.Learly:
    vmovapd %xmm5, %xmm0                /* return current r.r */
.Ldone:
    add    $72, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
    .size cg, .-cg

/* ---------------- constants ---------------- */
    .section .rodata
    .balign 8
.LC6:
    .double 6.0

    .section .note.GNU-stack,"",@progbits
