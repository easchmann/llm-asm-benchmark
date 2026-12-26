/* cg: conjugate-gradient solver for a 7-point Laplacian stencil
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * System V AMD64 ABI:
 *   rdi = nx, rsi = ny, rdx = nz, rcx = iters,
 *   r8 = b, r9 = x, 8(%rsp) = work
 *
 * All arithmetic is performed with exactly the same operations and in
 * exactly the same order as the reference C code, so the result is
 * bit-identical (no FMA, dot products accumulated sequentially).
 */

    .section .rodata
    .align 8
.LC6:   .double 6.0
.LC1:   .double 1.0

    .text
    .globl cg
    .type  cg, @function

/* ---- stack frame layout (relative to %rbp) ---- */
.equ NX,     -48
.equ NY,     -56
.equ NZ,     -64
.equ NN,     -72
.equ ITERS,  -80
.equ PB,     -88
.equ PX,     -96
.equ PR,     -104
.equ PP,     -112
.equ PQ,     -120
.equ NYNZ8,  -128
.equ NZ8,    -136
.equ RRV,    -144
.equ ALPHA,  -152
.equ ITC,    -160

/* ------------------------------------------------------------------
 * APPLY src : q <- A * (*src)      (src is a stack slot holding a ptr)
 *
 * Per grid line (fixed i,j) the stencil is evaluated in two sweeps:
 *   pass 1: v[k] = 6*u[k] - i-/i+/j-/j+ neighbours   (k = 0..nz-1)
 *   pass 2: v[k] -= u[k-1] ; v[k] -= u[k+1]          (where they exist)
 * which preserves the per-element operation order of the reference.
 *
 * Missing i/j neighbours are handled by loading the centre value and
 * multiplying it by a 0.0 factor, so no out-of-bounds access occurs and
 * the subtraction of +0.0 is exact.
 *
 * registers: r10=u line, r11=v line, r8=nz, r15=nz*8, rbx=i, r12=j,
 *            r13=i- byte off, r14=i+ byte off, rcx/rdx/rsi/rdi = nbr ptrs
 *            ymm0=6.0, ymm1..ymm4 = neighbour factors, ymm5/ymm6 temps
 * ------------------------------------------------------------------ */
.macro APPLY src
    mov     \src(%rbp), %r10
    mov     PQ(%rbp), %r11
    vbroadcastsd .LC6(%rip), %ymm0
    mov     NZ(%rbp), %r8
    mov     NZ8(%rbp), %r15
    xor     %rbx, %rbx
.Lai\@:
    cmp     NX(%rbp), %rbx
    jge     .Laid\@
    /* i-1 neighbour */
    vxorpd  %ymm1, %ymm1, %ymm1
    xor     %r13, %r13
    test    %rbx, %rbx
    jz      .Laim\@
    vbroadcastsd .LC1(%rip), %ymm1
    mov     NYNZ8(%rbp), %r13
    neg     %r13
.Laim\@:
    /* i+1 neighbour */
    vxorpd  %ymm2, %ymm2, %ymm2
    xor     %r14, %r14
    mov     NX(%rbp), %rax
    dec     %rax
    cmp     %rax, %rbx
    jge     .Laip\@
    vbroadcastsd .LC1(%rip), %ymm2
    mov     NYNZ8(%rbp), %r14
.Laip\@:
    xor     %r12, %r12
.Laj\@:
    cmp     NY(%rbp), %r12
    jge     .Lajd\@
    /* j-1 neighbour */
    vxorpd  %ymm3, %ymm3, %ymm3
    mov     %r10, %rsi
    test    %r12, %r12
    jz      .Lajm\@
    vbroadcastsd .LC1(%rip), %ymm3
    sub     %r15, %rsi
.Lajm\@:
    /* j+1 neighbour */
    vxorpd  %ymm4, %ymm4, %ymm4
    mov     %r10, %rdi
    mov     NY(%rbp), %rax
    dec     %rax
    cmp     %rax, %r12
    jge     .Lajp\@
    vbroadcastsd .LC1(%rip), %ymm4
    add     %r15, %rdi
.Lajp\@:
    lea     (%r10,%r13), %rcx          /* u + i- offset */
    lea     (%r10,%r14), %rdx          /* u + i+ offset */

    /* ---------------- pass 1 ---------------- */
    xor     %rax, %rax
    mov     %r8, %r9
    and     $-4, %r9
    jmp     .Lp1c\@
.Lp1v\@:
    vmovupd (%r10,%rax,8), %ymm5
    vmulpd  %ymm0, %ymm5, %ymm5
    vmovupd (%rcx,%rax,8), %ymm6
    vmulpd  %ymm1, %ymm6, %ymm6
    vsubpd  %ymm6, %ymm5, %ymm5
    vmovupd (%rdx,%rax,8), %ymm6
    vmulpd  %ymm2, %ymm6, %ymm6
    vsubpd  %ymm6, %ymm5, %ymm5
    vmovupd (%rsi,%rax,8), %ymm6
    vmulpd  %ymm3, %ymm6, %ymm6
    vsubpd  %ymm6, %ymm5, %ymm5
    vmovupd (%rdi,%rax,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vsubpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)
    add     $4, %rax
.Lp1c\@:
    cmp     %r9, %rax
    jl      .Lp1v\@
.Lp1s\@:
    cmp     %r8, %rax
    jge     .Lp1d\@
    vmovsd  (%r10,%rax,8), %xmm5
    vmulsd  %xmm0, %xmm5, %xmm5
    vmovsd  (%rcx,%rax,8), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  (%rdx,%rax,8), %xmm6
    vmulsd  %xmm2, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  (%rsi,%rax,8), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  (%rdi,%rax,8), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%rax,8)
    inc     %rax
    jmp     .Lp1s\@
.Lp1d\@:
    /* ---------------- pass 2 : k-direction ---------------- */
    cmp     $2, %r8
    jl      .Lald\@
    /* k = 0 : only right neighbour */
    vmovsd  (%r11), %xmm5
    vmovsd  8(%r10), %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11)
    /* k = nz-1 : only left neighbour */
    lea     -1(%r8), %rax
    vmovsd  (%r11,%rax,8), %xmm5
    vmovsd  -8(%r10,%rax,8), %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%rax,8)
    cmp     $3, %r8
    jl      .Lald\@
    mov     %r8, %r9
    sub     $2, %r9
    and     $-4, %r9
    inc     %r9                        /* end of vector part */
    mov     $1, %rax
    jmp     .Lp2c\@
.Lp2v\@:
    vmovupd (%r11,%rax,8), %ymm5
    vmovupd -8(%r10,%rax,8), %ymm6
    vsubpd  %ymm6, %ymm5, %ymm5
    vmovupd 8(%r10,%rax,8), %ymm6
    vsubpd  %ymm6, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)
    add     $4, %rax
.Lp2c\@:
    cmp     %r9, %rax
    jl      .Lp2v\@
    lea     -1(%r8), %rdx
.Lp2s\@:
    cmp     %rdx, %rax
    jge     .Lald\@
    vmovsd  (%r11,%rax,8), %xmm5
    vmovsd  -8(%r10,%rax,8), %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  8(%r10,%rax,8), %xmm6
    vsubsd  %xmm6, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%rax,8)
    inc     %rax
    jmp     .Lp2s\@
.Lald\@:
    add     %r15, %r10
    add     %r15, %r11
    inc     %r12
    jmp     .Laj\@
.Lajd\@:
    inc     %rbx
    jmp     .Lai\@
.Laid\@:
.endm

/* ------------------------------------------------------------------
 * DOT : xmm0 = sum_{i<rcx} rsi[i] * rdi[i]   (strictly sequential sum)
 * clobbers rax, rdx, xmm0, xmm1
 * ------------------------------------------------------------------ */
.macro DOT
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rax, %rax
    mov     %rcx, %rdx
    and     $-4, %rdx
    jmp     .Ldc\@
.Ldv\@:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdi,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%rsi,%rax,8), %xmm1
    vmulsd  8(%rdi,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  16(%rsi,%rax,8), %xmm1
    vmulsd  16(%rdi,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  24(%rsi,%rax,8), %xmm1
    vmulsd  24(%rdi,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $4, %rax
.Ldc\@:
    cmp     %rdx, %rax
    jl      .Ldv\@
.Lds\@:
    cmp     %rcx, %rax
    jge     .Ldd\@
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  (%rdi,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    inc     %rax
    jmp     .Lds\@
.Ldd\@:
.endm

/* ------------------------------------------------------------------ */
cg:
    mov     8(%rsp), %rax              /* work */
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $200, %rsp

    mov     %rdi, NX(%rbp)
    mov     %rsi, NY(%rbp)
    mov     %rdx, NZ(%rbp)
    mov     %rcx, ITERS(%rbp)
    mov     %r8,  PB(%rbp)
    mov     %r9,  PX(%rbp)

    mov     %rsi, %r10
    imul    %rdx, %r10                 /* ny*nz */
    mov     %r10, %r11
    shl     $3, %r11
    mov     %r11, NYNZ8(%rbp)
    mov     %rdx, %r11
    shl     $3, %r11
    mov     %r11, NZ8(%rbp)
    mov     %r10, %rcx
    imul    %rdi, %rcx                 /* n = nx*ny*nz */
    mov     %rcx, NN(%rbp)

    mov     %rax, PR(%rbp)             /* r = work      */
    lea     (%rax,%rcx,8), %r10
    mov     %r10, PP(%rbp)             /* p = work + n  */
    lea     (%r10,%rcx,8), %r10
    mov     %r10, PQ(%rbp)             /* q = work + 2n */

    /* q = A*x */
    APPLY   PX

    /* r = b - q ; p = r */
    mov     PB(%rbp), %rsi
    mov     PQ(%rbp), %rdi
    mov     PR(%rbp), %r8
    mov     PP(%rbp), %r9
    mov     NN(%rbp), %rcx
    mov     %rcx, %rdx
    and     $-4, %rdx
    xor     %rax, %rax
    jmp     .LI1c
.LI1v:
    vmovupd (%rsi,%rax,8), %ymm0
    vsubpd  (%rdi,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rax,8)
    vmovupd %ymm0, (%r9,%rax,8)
    add     $4, %rax
.LI1c:
    cmp     %rdx, %rax
    jl      .LI1v
.LI1s:
    cmp     %rcx, %rax
    jge     .LI1d
    vmovsd  (%rsi,%rax,8), %xmm0
    vsubsd  (%rdi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    vmovsd  %xmm0, (%r9,%rax,8)
    inc     %rax
    jmp     .LI1s
.LI1d:

    /* rr = dot(r,r) */
    mov     PR(%rbp), %rsi
    mov     %rsi, %rdi
    mov     NN(%rbp), %rcx
    DOT
    vmovsd  %xmm0, RRV(%rbp)

    movq    $0, ITC(%rbp)
.LMAIN:
    mov     ITC(%rbp), %rax
    cmp     ITERS(%rbp), %rax
    jge     .LEND

    /* q = A*p */
    APPLY   PP

    /* alpha = rr / dot(p,q) */
    mov     PP(%rbp), %rsi
    mov     PQ(%rbp), %rdi
    mov     NN(%rbp), %rcx
    DOT
    vmovsd  RRV(%rbp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, ALPHA(%rbp)
    vbroadcastsd ALPHA(%rbp), %ymm7

    /* x += alpha*p ; r -= alpha*q */
    mov     PX(%rbp), %r8
    mov     PP(%rbp), %r9
    mov     PR(%rbp), %r10
    mov     PQ(%rbp), %r11
    mov     NN(%rbp), %rcx
    mov     %rcx, %rdx
    and     $-4, %rdx
    xor     %rax, %rax
    jmp     .LI2c
.LI2v:
    vmovupd (%r9,%rax,8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vaddpd  (%r8,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rax,8)
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  %ymm7, %ymm1, %ymm1
    vmovupd (%r10,%rax,8), %ymm2
    vsubpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rax,8)
    add     $4, %rax
.LI2c:
    cmp     %rdx, %rax
    jl      .LI2v
.LI2s:
    cmp     %rcx, %rax
    jge     .LI2d
    vmovsd  (%r9,%rax,8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vaddsd  (%r8,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rax,8)
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vmovsd  (%r10,%rax,8), %xmm2
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%rax,8)
    inc     %rax
    jmp     .LI2s
.LI2d:

    /* rr_new = dot(r,r) ; beta = rr_new/rr ; rr = rr_new */
    mov     PR(%rbp), %rsi
    mov     %rsi, %rdi
    mov     NN(%rbp), %rcx
    DOT
    vmovsd  RRV(%rbp), %xmm1
    vmovsd  %xmm0, RRV(%rbp)
    vdivsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, ALPHA(%rbp)
    vbroadcastsd ALPHA(%rbp), %ymm7

    /* p = r + beta*p */
    mov     PP(%rbp), %r9
    mov     PR(%rbp), %r10
    mov     NN(%rbp), %rcx
    mov     %rcx, %rdx
    and     $-4, %rdx
    xor     %rax, %rax
    jmp     .LI3c
.LI3v:
    vmovupd (%r9,%rax,8), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vaddpd  (%r10,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)
    add     $4, %rax
.LI3c:
    cmp     %rdx, %rax
    jl      .LI3v
.LI3s:
    cmp     %rcx, %rax
    jge     .LI3d
    vmovsd  (%r9,%rax,8), %xmm0
    vmulsd  %xmm7, %xmm0, %xmm0
    vaddsd  (%r10,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rax,8)
    inc     %rax
    jmp     .LI3s
.LI3d:

    incq    ITC(%rbp)
    jmp     .LMAIN

.LEND:
    vmovsd  RRV(%rbp), %xmm0
    vzeroupper
    add     $200, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   cg, .-cg
    .section .note.GNU-stack,"",@progbits
