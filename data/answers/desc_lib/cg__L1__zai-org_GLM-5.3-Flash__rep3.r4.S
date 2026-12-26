/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * System V x86-64, GNU assembler (AT&T syntax).
 *
 * args: nx=rdi, ny=rsi, nz=rdx, iters=rcx, b=r8, x=r9,
 *       work = 7th (stack) argument, found at [rsp+88] after prologue
 *       (entry rsp + 8, minus 48 bytes of pushes and 32 bytes of frame).
 *
 * work is used as:  q = work[0..n)    A result
 *                   r = work[n..2n)   residual
 *                   p = work[2n..3n)  search direction
 * where n = nx*ny*nz doubles (n*8 bytes per slice).
 *
 * q = A(src) is accumulated in one pass per signed direction.  Every
 * pass keeps all accesses inside the arrays by construction:
 *   i: q[e] -= src[e-plane]          for e in [plane, n*8)
 *      q[e] -= src[e+plane]          for e in [0, n*8-plane)
 *   j: per plane, run of (ny-1)*row bytes:
 *      q[plane+row+t] -= src[plane+t]     (rows 1..ny-1)
 *      q[plane+t]     -= src[plane+row+t] (rows 0..ny-2)
 *   k: per row (rows are contiguous slices of nx*ny*row bytes),
 *      run of (nz-1)*8 bytes:
 *      q[row+8+t] -= src[row+t]   (k = 1..nz-1)
 *      q[row+t]   -= src[row+8+t] (k = 0..nz-2)
 * Since every run reads only src and writes only q, the passes are
 * independent and may run in any order.
 */
    .text
    .globl cg
    .type cg, @function

    .section .rodata
    .balign 32
.Lc6:
    .double 6.0, 6.0, 6.0, 6.0

    .text
cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $32, %rsp                /* [rsp+16] = iters; work at [rsp+88] */

    mov  %rcx, 16(%rsp)           /* iters */
    mov  %r9,  %r13               /* x */
    mov  %r9,  %r12               /* current src for A (x first, then p) */
    mov  %r8,  %r11               /* b */
    mov  %rdi, %r10
    imul %rsi, %r10
    imul %rdx, %r10
    shl  $3,   %r10               /* r10 = n*8 bytes of one array */
    mov  %rsi, %rbx
    imul %rdx, %rbx
    shl  $3,   %rbx               /* rbx = plane (i-stride) bytes */
    mov  %rdx, %rbp
    shl  $3,   %rbp               /* rbp = row (j-stride) bytes */
    mov  88(%rsp), %r14           /* work: q@0 r@n8 p@2n8 */

    lea  .Lr_bq(%rip), %r15
    jmp  .LcomputeA               /* q = A(x) */

/* ---- r = b - q ------------------------------------------------------ */
.Lr_bq:
    mov  %r11, %rdi               /* b */
    mov  %r14, %rdx               /* q */
    lea  (%r14,%r10), %rcx        /* r */
    mov  %r10, %rsi
1:  cmp  $32, %rsi
    jb   2f
    vmovupd (%rdi), %ymm0
    vmovupd (%rdx), %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    add  $32, %rdi
    add  $32, %rdx
    add  $32, %rcx
    sub  $32, %rsi
    jmp  1b
2:  test %rsi, %rsi
    jz   3f
    vmovsd (%rdi), %xmm0
    vmovsd (%rdx), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx)
    add  $8, %rdi
    add  $8, %rdx
    add  $8, %rcx
    sub  $8, %rsi
    jmp  2b

/* ---- p = r ---------------------------------------------------------- */
3:  lea  (%r14,%r10), %rdx        /* r */
    lea  (%r14,%r10,2), %rcx      /* p */
    mov  %r10, %rsi
4:  cmp  $32, %rsi
    jb   5f
    vmovupd (%rdx), %ymm0
    vmovupd %ymm0, (%rcx)
    add  $32, %rdx
    add  $32, %rcx
    sub  $32, %rsi
    jmp  4b
5:  test %rsi, %rsi
    jz   6f
    vmovsd (%rdx), %xmm0
    vmovsd %xmm0, (%rcx)
    add  $8, %rdx
    add  $8, %rcx
    sub  $8, %rsi
    jmp  5b

/* ---- rr = r.r ------------------------------------------------------- */
6:  lea  (%r14,%r10), %rdi
    vxorpd %ymm8, %ymm8, %ymm8
    vxorpd %xmm10, %xmm10, %xmm10
    mov  %r10, %rax
7:  cmp  $32, %rax
    jb   8f
    vmovupd (%rdi), %ymm0
    vmulpd %ymm0, %ymm0, %ymm0
    vaddpd %ymm0, %ymm8, %ymm8
    add  $32, %rdi
    sub  $32, %rax
    jmp  7b
8:  test %rax, %rax
    jz   9f
    vmovsd (%rdi), %xmm0
    vmulsd %xmm0, %xmm0, %xmm0
    vaddsd %xmm0, %xmm10, %xmm10
    add  $8, %rdi
    sub  $8, %rax
    jmp  8b
9:  vextractf128 $1, %ymm8, %xmm0
    vaddpd %xmm8, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm10, %xmm0, %xmm0
    vmovaps %xmm0, %xmm6          /* rr */
    lea  (%r14,%r10,2), %r12      /* iteration source = p */

/* ===================== main CG loop ================================== */
.Ltop:
    mov  16(%rsp), %rcx
    test %rcx, %rcx
    jz   .Lfin
    dec  %rcx
    mov  %rcx, 16(%rsp)
    lea  .Lbody(%rip), %r15
    jmp  .LcomputeA               /* q = A(p) */

.Lbody:
/* ---- pdot = p.q ---- */
    mov  %r12, %rdi               /* p */
    mov  %r14, %rsi               /* q */
    vxorpd %ymm8, %ymm8, %ymm8
    vxorpd %xmm10, %xmm10, %xmm10
    mov  %r10, %rax
10: cmp  $32, %rax
    jb   11f
    vmovupd (%rdi), %ymm0
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm8, %ymm8
    add  $32, %rdi
    add  $32, %rsi
    sub  $32, %rax
    jmp  10b
11: test %rax, %rax
    jz   12f
    vmovsd (%rdi), %xmm0
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm10, %xmm10
    add  $8, %rdi
    add  $8, %rsi
    sub  $8, %rax
    jmp  11b
12: vextractf128 $1, %ymm8, %xmm0
    vaddpd %xmm8, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm10, %xmm0, %xmm0
    vdivsd %xmm0, %xmm6, %xmm3    /* alpha = rr / pdot */
    vpermilpd $0, %xmm3, %xmm4
    vinsertf128 $1, %xmm4, %ymm4, %ymm4

/* ---- x += alpha*p ; r -= alpha*q ---- */
    mov  %r13, %rdi               /* x */
    mov  %r12, %rsi               /* p */
    mov  %r14, %rdx               /* q */
    lea  (%r14,%r10), %rcx        /* r */
    mov  %r10, %rax
13: cmp  $32, %rax
    jb   14f
    vmovupd (%rsi), %ymm0
    vmulpd %ymm4, %ymm0, %ymm0
    vmovupd (%rdi), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)         /* x += alpha*p */
    vmovupd (%rdx), %ymm1
    vmulpd %ymm4, %ymm1, %ymm1
    vmovupd (%rcx), %ymm2
    vsubpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)         /* r -= alpha*q */
    add  $32, %rdi
    add  $32, %rsi
    add  $32, %rdx
    add  $32, %rcx
    sub  $32, %rax
    jmp  13b
14: test %rax, %rax
    jz   15f
    vmovsd (%rsi), %xmm0
    vmulsd %xmm3, %xmm0, %xmm0
    vmovsd (%rdi), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi)
    vmovsd (%rdx), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vmovsd (%rcx), %xmm2
    vsubsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rcx)
    add  $8, %rdi
    add  $8, %rsi
    add  $8, %rdx
    add  $8, %rcx
    sub  $8, %rax
    jmp  14b

/* ---- rrn = r.r ---- */
15: lea  (%r14,%r10), %rdi
    vxorpd %ymm8, %ymm8, %ymm8
    vxorpd %xmm10, %xmm10, %xmm10
    mov  %r10, %rax
16: cmp  $32, %rax
    jb   17f
    vmovupd (%rdi), %ymm0
    vmulpd %ymm0, %ymm0, %ymm0
    vaddpd %ymm0, %ymm8, %ymm8
    add  $32, %rdi
    sub  $32, %rax
    jmp  16b
17: test %rax, %rax
    jz   18f
    vmovsd (%rdi), %xmm0
    vmulsd %xmm0, %xmm0, %xmm0
    vaddsd %xmm0, %xmm10, %xmm10
    add  $8, %rdi
    sub  $8, %rax
    jmp  17b
18: vextractf128 $1, %ymm8, %xmm0
    vaddpd %xmm8, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm10, %xmm0, %xmm0
    vmovaps %xmm0, %xmm7          /* rrn */

/* ---- beta = rrn/rr ; p = r + beta*p ---- */
    vdivsd %xmm6, %xmm7, %xmm5
    vpermilpd $0, %xmm5, %xmm4
    vinsertf128 $1, %xmm4, %ymm4, %ymm4
    mov  %r12, %rdi               /* p */
    lea  (%r14,%r10), %rsi        /* r */
    mov  %r10, %rax
19: cmp  $32, %rax
    jb   20f
    vmovupd (%rdi), %ymm0
    vmulpd %ymm4, %ymm0, %ymm0
    vmovupd (%rsi), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    add  $32, %rdi
    add  $32, %rsi
    sub  $32, %rax
    jmp  19b
20: test %rax, %rax
    jz   21f
    vmovsd (%rdi), %xmm0
    vmulsd %xmm5, %xmm0, %xmm0
    vmovsd (%rsi), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    add  $8, %rdi
    add  $8, %rsi
    sub  $8, %rax
    jmp  20b
21: vmovaps %xmm7, %xmm6         /* rr = rrn */
    jmp  .Ltop

.Lfin:
    vmovaps %xmm6, %xmm0
    vzeroupper
    add  $32, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

/* =====================================================================
 * .LcomputeA: q[] = 6*src - neighbours (entered via jmp, exit *%r15)
 *   in : r12 = src base, r14 = q base, r10 = n*8,
 *        rbx = plane bytes, rbp = row bytes
 *   out: q = 6*src - src(i-1) - src(i+1) - src(j-1) - src(j+1)
 *             - src(k-1) - src(k+1)  (out-of-grid neighbours omitted)
 *   clobbers: rax rcx rdx rsi rdi r8 r9 ymm0 ymm1 ymm5
 * ===================================================================== */
.LcomputeA:
/* ---- q = 6*src over the whole array ---- */
    mov  %r12, %rsi
    mov  %r14, %rdi
    mov  %r10, %rcx
    vmovupd .Lc6(%rip), %ymm5
.Lfill:
    cmp  $32, %rcx
    jb   .Lfillt
    vmovupd (%rsi), %ymm0
    vmulpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    add  $32, %rsi
    add  $32, %rdi
    sub  $32, %rcx
    jmp  .Lfill
.Lfillt:
    test %rcx, %rcx
    jz   .Lim
    vmovsd (%rsi), %xmm0
    vmulpd %xmm5, %xmm0, %xmm1
    vmovsd %xmm1, (%rdi)
    add  $8, %rsi
    add  $8, %rdi
    sub  $8, %rcx
    jmp  .Lfillt

/* ---- i-direction: two whole-array passes ---- */
.Lim:
    mov  %r10, %rcx
    sub  %rbx, %rcx               /* count = n*8 - plane */
    jle  .Lip                      /* nx == 1: no i-neighbours */
    lea  (%r14,%rbx), %rdi        /* dst = q + plane */
    mov  %r12, %rsi               /* src */
.LimL:
    cmp  $32, %rcx
    jb   .LimT
    vmovupd (%rsi), %ymm0
    vmovupd (%rdi), %ymm1
    vsubpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    add  $32, %rdi
    add  $32, %rsi
    sub  $32, %rcx
    jmp  .LimL
.LimT:
    test %rcx, %rcx
    jz   .Lip
    vmovsd (%rsi), %xmm0
    vmovsd (%rdi), %xmm1
    vsubsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi)
    add  $8, %rdi
    add  $8, %rsi
    sub  $8, %rcx
    jmp  .LimT

.Lip:
    mov  %r10, %rcx
    sub  %rbx, %rcx
    jle  .Ljdir
    mov  %r14, %rdi               /* dst = q */
    lea  (%r12,%rbx), %rsi        /* src + plane */
.LipL:
    cmp  $32, %rcx
    jb   .LipT
    vmovupd (%rsi), %ymm0
    vmovupd (%rdi), %ymm1
    vsubpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    add  $32, %rdi
    add  $32, %rsi
    sub  $32, %rcx
    jmp  .LipL
.LipT:
    test %rcx, %rcx
    jz   .Ljdir
    vmovsd (%rsi), %xmm0
    vmovsd (%rdi), %xmm1
    vsubsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi)
    add  $8, %rdi
    add  $8, %rsi
    sub  $8, %rcx
    jmp  .LipT

/* ---- j-direction: per plane two runs of (ny-1)*row bytes ---- */
.Ljdir:
    mov  %r10, %rax
    xor  %edx, %edx
    div  %rbx                     /* plane count = nx */
    mov  %rax, %rcx
    mov  %r14, %rdi               /* q plane base */
    mov  %r12, %r8                /* src plane base */
.Ljloop:
    mov  %rbx, %rax
    sub  %rbp, %rax               /* runbytes = (ny-1)*row */
    jle  .Ljskip                   /* ny == 1: skip whole plane */
    /* q rows 1..ny-1 -= src rows 0..ny-2 */
    mov  %rdi, %rdx
    add  %rbp, %rdx               /* dst = plane + row */
    mov  %rax, %rsi
.LjmL:
    cmp  $32, %rsi
    jb   .LjmT
    vmovupd (%rdx), %ymm1
    vmovupd (%r8), %ymm0
    vsubpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    add  $32, %rdx
    add  $32, %r8
    sub  $32, %rsi
    jmp  .LjmL
.LjmT:
    test %rsi, %rsi
    jz   .Ljplus
    vmovsd (%rdx), %xmm1
    vmovsd (%r8), %xmm0
    vsubsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    add  $8, %rdx
    add  $8, %r8
    sub  $8, %rsi
    jmp  .LjmT
.Ljplus:
    /* q rows 0..ny-2 -= src rows 1..ny-1 */
    mov  %rdi, %rdx               /* dst = plane */
    mov  %r8, %r9
    sub  %rax, %r9                /* src plane base */
    add  %rbp, %r9                /* src plane + row */
    mov  %rax, %rsi
.LjpL:
    cmp  $32, %rsi
    jb   .LjpT
    vmovupd (%rdx), %ymm1
    vmovupd (%r9), %ymm0
    vsubpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    add  $32, %rdx
    add  $32, %r9
    sub  $32, %rsi
    jmp  .LjpL
.LjpT:
    test %rsi, %rsi
    jz   .Ljnext
    vmovsd (%rdx), %xmm1
    vmovsd (%r9), %xmm0
    vsubsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    add  $8, %rdx
    add  $8, %r9
    sub  $8, %rsi
    jmp  .LjpT
.Ljnext:
    add  %rbx, %rdi               /* next q plane */
    mov  %r9, %r8                 /* next src plane (src_plane + plane) */
    dec  %rcx
    jnz  .Ljloop
    jmp  .Lkdir
.Ljskip:
    add  %rbx, %rdi
    add  %rbx, %r8
    dec  %rcx
    jnz  .Ljloop
    jmp  .Lkdir

/* ---- k-direction: per row two runs of (nz-1)*8 bytes ---- */
.Lkdir:
    mov  %r10, %rax
    xor  %edx, %edx
    div  %rbp                     /* rows = nx*ny */
    mov  %rax, %rcx
    mov  %r14, %rdi               /* q row base */
    mov  %r12, %r8                /* src row base */
.Lkloop:
    mov  %rbp, %rax
    sub  $8, %rax                 /* runbytes = (nz-1)*8 */
    jle  .Lkskip                   /* nz == 1: skip whole row */
    /* q k=1..nz-1 -= src k=0..nz-2 */
    mov  %rdi, %rdx
    add  $8, %rdx                 /* dst = row + 8 */
    mov  %rax, %rsi
.LkmL:
    cmp  $32, %rsi
    jb   .LkmT
    vmovupd (%rdx), %ymm1
    vmovupd (%r8), %ymm0
    vsubpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    add  $32, %rdx
    add  $32, %r8
    sub  $32, %rsi
    jmp  .LkmL
.LkmT:
    test %rsi, %rsi
    jz   .Lkplus
    vmovsd (%rdx), %xmm1
    vmovsd (%r8), %xmm0
    vsubsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    add  $8, %rdx
    add  $8, %r8
    sub  $8, %rsi
    jmp  .LkmT
.Lkplus:
    /* q k=0..nz-2 -= src k=1..nz-1 */
    mov  %rdi, %rdx               /* dst = row */
    mov  %r8, %r9
    sub  %rax, %r9                /* src row base */
    add  $8, %r9                  /* src row + 8 = first forward source */
    mov  %rax, %rsi
.LkpL:
    cmp  $32, %rsi
    jb   .LkpT
    vmovupd (%rdx), %ymm1
    vmovupd (%r9), %ymm0
    vsubpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    add  $32, %rdx
    add  $32, %r9
    sub  $32, %rsi
    jmp  .LkpL
.LkpT:
    test %rsi, %rsi
    jz   .Lknext
    vmovsd (%rdx), %xmm1
    vmovsd (%r9), %xmm0
    vsubsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdx)
    add  $8, %rdx
    add  $8, %r9
    sub  $8, %rsi
    jmp  .LkpT
.Lknext:
    add  %rbp, %rdi               /* next q row */
    mov  %r9, %r8                 /* next src row (src_row + row) */
    dec  %rcx
    jnz  .Lkloop
    jmp  .LAdone
.Lkskip:
    add  %rbp, %rdi
    add  %rbp, %r8
    dec  %rcx
    jnz  .Lkloop
.LAdone:
    jmp  *%r15

    .size cg, .-cg

    .section .note.GNU-stack,"",@progbits
