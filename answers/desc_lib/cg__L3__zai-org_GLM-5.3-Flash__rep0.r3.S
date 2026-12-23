/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Unpreconditioned conjugate gradient for the 3D 7-point Laplacian
 *   (A u)(i,j,k) = 6*u(i,j,k) - u at the six existing neighbours
 * with zero outside the grid.  Point (i,j,k) maps to index
 * (i*ny + j)*nz + k.
 *
 * Scratch layout inside work (n = nx*ny*nz doubles):
 *   work[0   .. n)    A*p   (also holds A*x during startup)
 *   work[n   .. 2n)   residual r
 *   work[2n .. 3n)    search direction p
 *
 * Grid strides are kept in bytes:
 *   r14 = 8*nz        (j stride)
 *   r15 = 8*ny*nz     (i stride)
 *
 * Calling convention (System V): nx=%rdi, ny=%rsi, nz=%rdx,
 * iters=%rcx, b=%r8, x=%r9, work=first stack argument.
 *
 * Only AVX (SSE2 subset included) is used.  No external calls.
 */

    .text
    .globl  cg
    .type   cg, @function

/* ===========================================================================
 * .Lpt : one grid point of the stencil.
 *   r11 = row base (address of src[i][j][0])
 *   rcx = k
 *   r8d = row flags:  bit2 j-1 exists, bit3 j+1 exists,
 *                     bit4 i-1 exists, bit5 i+1 exists
 *   r9  = dst - src  (byte delta, dst is inside work)
 *   rbx = nx, rbp = ny, r13 = nz, r14 = j stride, r15 = i stride
 *   clobbers rax, rsi, xmm0, xmm2 ; preserves everything else
 * ===========================================================================
 */
.Lpt:
    lea    (%r11,%rcx,8), %rax        /* element address */
    vmovsd (%rax), %xmm0              /* u */
    vxorpd %xmm2, %xmm2, %xmm2        /* neighbour sum */
    test   %ecx, %ecx                 /* k-1 neighbour */
    jz     1f
    vaddsd -8(%rax), %xmm2, %xmm2
1:  lea    1(%rcx), %rsi              /* k+1 neighbour */
    cmp    %r13, %rsi
    jae    2f
    vaddsd 8(%rax), %xmm2, %xmm2
2:  test   $4, %r8d                   /* j-1 neighbour */
    jz     3f
    mov    %rax, %rsi
    sub    %r14, %rsi
    vaddsd (%rsi), %xmm2, %xmm2
3:  test   $8, %r8d                   /* j+1 neighbour */
    jz     4f
    vaddsd (%rax,%r14), %xmm2, %xmm2
4:  test   $16, %r8d                  /* i-1 neighbour */
    jz     5f
    mov    %rax, %rsi
    sub    %r15, %rsi
    vaddsd (%rsi), %xmm2, %xmm2
5:  test   $32, %r8d                  /* i+1 neighbour */
    jz     6f
    vaddsd (%rax,%r15), %xmm2, %xmm2
6:  vmulsd .Lsix(%rip), %xmm0, %xmm0  /* 6*u */
    vsubsd %xmm2, %xmm0, %xmm0        /* minus neighbour sum */
    lea    (%rax,%r9), %rsi           /* destination element */
    vmovsd %xmm0, (%rsi)
    ret

/* ===========================================================================
 * .Lap : dst = A src ;  rdi = src base, rsi = dst base
 * Interior rows (all four i and j neighbours present) run a 4 wide AVX
 * loop over k with a scalar tail; rows on the i or j faces
 * run the fully scalar loop via .Lpt.  The k edges (k=0 and the last
 * points of every row) are handled by .Lpt as well.
 * Clobbers rax,rcx,rdx,rsi,rdi,r8-r12, xmm/ymm.  Preserves rsp and
 * rbx,rbp,r12-r15.
 * ===========================================================================
 */
.Lap:
    mov    %rsi, %r9
    sub    %rdi, %r9                  /* delta = dst - src */
    xor    %r10d, %r10d               /* i = 0 */
.Lap_i:
    cmp    %rbx, %r10
    jae    .Lap_ret
    mov    %r10, %rax
    imul   %r15, %rax
    add    %rdi, %rax
    mov    %rax, %r11                 /* row base for j = 0 */
    xor    %edx, %edx                 /* j = 0 */
.Lap_j:
    cmp    %rbp, %rdx
    jae    .Lap_ijdone
    xor    %r8d, %r8d                 /* build flags */
    test   %r10, %r10
    jz     1f
    or     $16, %r8d
1:  lea    1(%r10), %rax
    cmp    %rbx, %rax
    jae    2f
    or     $32, %r8d
2:  test   %rdx, %rdx
    jz     3f
    or     $4, %r8d
3:  lea    1(%rdx), %rax
    cmp    %rbp, %rax
    jae    4f
    or     $8, %r8d
4:  cmp    $60, %r8d                  /* all four neighbours present? */
    jne    .Lap_scalar

    /* ---- interior row: k = 0 scalar, then vector sweep, then tail ---- */
    xor    %ecx, %ecx
    call   .Lpt                       /* k = 0 */
    mov    %r13, %rsi
    sub    $4, %rsi                   /* vector limit = nz - 4 */
    mov    $1, %ecx
    lea    8(%r11), %rax              /* element at k = 1 */
.Lvec:
    cmp    %rsi, %rcx
    jge    .Lvtail
    vmovupd (%rax), %ymm0             /* centre */
    vmovupd -8(%rax), %ymm1           /* k-1 */
    vmovupd 8(%rax), %ymm2            /* k+1 */
    vmovupd (%rax,%r14), %ymm3        /* j+1 */
    mov    %rax, %r12
    sub    %r14, %r12
    vmovupd (%r12), %ymm4             /* j-1 */
    vmovupd (%rax,%r15), %ymm5        /* i+1 */
    mov    %rax, %r12
    sub    %r15, %r12
    vmovupd (%r12), %ymm6             /* i-1 */
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm4, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vaddpd %ymm6, %ymm1, %ymm1
    vmulpd .Lsix(%rip), %ymm0, %ymm0
    vsubpd %ymm1, %ymm0, %ymm0
    lea    (%rax,%r9), %r12
    vmovupd %ymm0, (%r12)
    add    $32, %rax
    add    $4, %rcx
    jmp    .Lvec
.Lvtail:
    cmp    %r13, %rcx
    jae    .Lrowend
    call   .Lpt
    inc    %rcx
    jmp    .Lvtail

.Lap_scalar:
    xor    %ecx, %ecx
.Lap_sc:
    cmp    %r13, %rcx
    jae    .Lrowend
    call   .Lpt
    inc    %rcx
    jmp    .Lap_sc

.Lrowend:
    add    %r14, %r11                 /* next j row */
    inc    %rdx
    jmp    .Lap_j
.Lap_ijdone:
    inc    %r10
    jmp    .Lap_i
.Lap_ret:
    ret

/* ===========================================================================
 * .Ldot : xmm0 = sum a[i]*b[i] ;  rdi = a, rsi = b, rdx = n
 * ===========================================================================
 */
.Ldot:
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
.Ld8:
    cmp    $8, %rdx
    jb     .Ld4
    vmovupd (%rdi), %ymm2
    vmovupd (%rsi), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vmovupd 32(%rdi), %ymm4
    vmovupd 32(%rsi), %ymm5
    vmulpd %ymm5, %ymm4, %ymm4
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm4, %ymm1, %ymm1
    add    $64, %rdi
    add    $64, %rsi
    sub    $8, %rdx
    jmp    .Ld8
.Ld4:
    cmp    $4, %rdx
    jb     .Lds
    vmovupd (%rdi), %ymm2
    vmovupd (%rsi), %ymm3
    vmulpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0
    add    $32, %rdi
    add    $32, %rsi
    sub    $4, %rdx
    jmp    .Ld4
.Lds:
    test   %rdx, %rdx
    je     .Ldr
    vmovsd (%rdi), %xmm2
    vmovsd (%rsi), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    add    $8, %rdi
    add    $8, %rsi
    dec    %rdx
    jmp    .Lds
.Ldr:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm0, %xmm2, %xmm2
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm1, %xmm3, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm0
    ret

/* ===========================================================================
 * .Linit : r = b - A x ;  p = r ;  xmm0 = r.r
 *   rdi = A x, rsi = b, rdx = n, r8 = r destination, r9 = p destination
 * ===========================================================================
 */
.Linit:
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
.Lni8:
    cmp    $8, %rdx
    jb     .Lni4
    vmovupd (%rdi), %ymm2
    vmovupd (%rsi), %ymm3
    vsubpd %ymm2, %ymm3, %ymm4        /* rv = b - Ax */
    vmulpd %ymm4, %ymm4, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm4, (%r8)
    vmovupd %ymm4, (%r9)
    vmovupd 32(%rdi), %ymm2
    vmovupd 32(%rsi), %ymm3
    vsubpd %ymm2, %ymm3, %ymm4
    vmulpd %ymm4, %ymm4, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1
    vmovupd %ymm4, 32(%r8)
    vmovupd %ymm4, 32(%r9)
    add    $64, %rdi
    add    $64, %rsi
    add    $64, %r8
    add    $64, %r9
    sub    $8, %rdx
    jmp    .Lni8
.Lni4:
    cmp    $4, %rdx
    jb     .Lnis
    vmovupd (%rdi), %ymm2
    vmovupd (%rsi), %ymm3
    vsubpd %ymm2, %ymm3, %ymm4
    vmulpd %ymm4, %ymm4, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0
    vmovupd %ymm4, (%r8)
    vmovupd %ymm4, (%r9)
    add    $32, %rdi
    add    $32, %rsi
    add    $32, %r8
    add    $32, %r9
    sub    $4, %rdx
    jmp    .Lni4
.Lnis:
    vxorpd %xmm2, %xmm2, %xmm2
.Lnil:
    test   %rdx, %rdx
    je     .Lnie
    vmovsd (%rdi), %xmm3
    vmovsd (%rsi), %xmm4
    vsubsd %xmm3, %xmm4, %xmm4
    vmulsd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    vmovsd %xmm4, (%r8)
    vmovsd %xmm4, (%r9)
    add    $8, %rdi
    add    $8, %rsi
    add    $8, %r8
    add    $8, %r9
    dec    %rdx
    jmp    .Lnil
.Lnie:
    vextractf128 $1, %ymm0, %xmm3
    vaddpd %xmm0, %xmm3, %xmm3
    vextractf128 $1, %ymm1, %xmm4
    vaddpd %xmm1, %xmm4, %xmm4
    vaddpd %xmm4, %xmm3, %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd %xmm4, %xmm3, %xmm0
    ret

/* ===========================================================================
 * .Lfupd : x += alpha*p ;  r -= alpha*Ap
 *   xmm0 = alpha, rdi = p, rsi = Ap, rdx = x, rcx = r, r8 = n
 * ===========================================================================
 */
.Lfupd:
    vbroadcastsd %xmm0, %ymm8
.Lfu4:
    cmp    $4, %r8
    jb     .Lfus
    vmovupd (%rdi), %ymm1
    vmulpd %ymm8, %ymm1, %ymm1
    vmovupd (%rdx), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    vmovupd (%rsi), %ymm3
    vmulpd %ymm8, %ymm3, %ymm3
    vmovupd (%rcx), %ymm4
    vsubpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx)
    add    $32, %rdi
    add    $32, %rsi
    add    $32, %rdx
    add    $32, %rcx
    sub    $4, %r8
    jmp    .Lfu4
.Lfus:
    test   %r8, %r8
    je     .Lfue
    vmovsd (%rdi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rdx), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdx)
    vmovsd (%rsi), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd (%rcx), %xmm4
    vsubsd %xmm3, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx)
    add    $8, %rdi
    add    $8, %rsi
    add    $8, %rdx
    add    $8, %rcx
    dec    %r8
    jmp    .Lfus
.Lfue:
    ret

/* ===========================================================================
 * .Lpupd : p = r + beta*p ;  xmm0 = beta, rdi = r, rsi = p, rdx = n
 * ===========================================================================
 */
.Lpupd:
    vbroadcastsd %xmm0, %ymm8
.Lpu4:
    cmp    $4, %rdx
    jb     .Lpus
    vmovupd (%rsi), %ymm1
    vmulpd %ymm8, %ymm1, %ymm1
    vmovupd (%rdi), %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    add    $32, %rdi
    add    $32, %rsi
    sub    $4, %rdx
    jmp    .Lpu4
.Lpus:
    test   %rdx, %rdx
    je     .Lpue
    vmovsd (%rsi), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%rdi), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi)
    add    $8, %rdi
    add    $8, %rsi
    dec    %rdx
    jmp    .Lpus
.Lpue:
    ret

/* ===========================================================================
 * cg
 * Stack frame (offsets from rsp after the prologue; stack args start at
 * 8(%rsp) on entry, i.e. 112 bytes higher after 6 pushes and sub $64):
 *    0: n       8: x      16: work    24: iters    32: b    40: rr
 *  120: work (the single stack-passed argument)
 * Callee-saved registers used:
 *   rbx = nx   rbp = ny   r13 = nz   r14 = j stride   r15 = i stride
 * ===========================================================================
 */
cg:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $64, %rsp

    /* integer args 1..6 come in registers, arg 7 (work) on the stack */
    mov    %rdi, %rbx                 /* nx */
    mov    %rsi, %rbp                 /* ny */
    mov    %rdx, %r13                 /* nz */
    mov    %rcx, 24(%rsp)             /* iters */
    mov    %r8, 32(%rsp)              /* b */
    mov    %r9, 8(%rsp)               /* x */
    mov    120(%rsp), %rax
    mov    %rax, 16(%rsp)             /* work */

    mov    %r13, %r14
    shl    $3, %r14                   /* j stride bytes = 8*nz */
    mov    %rbp, %r15
    imul   %r13, %r15
    shl    $3, %r15                   /* i stride bytes = 8*ny*nz */
    mov    %rbx, %rax
    imul   %rbp, %rax
    imul   %r13, %rax
    mov    %rax, (%rsp)               /* n = nx*ny*nz */

    /* ---- startup: A x -> work[0..n) ---------------------------------- */
    mov    8(%rsp), %rdi              /* src = x */
    mov    16(%rsp), %rsi             /* dst = work */
    call   .Lap

    /* ---- r = b - A x ;  p = r ;  rr = r.r ----------------------------- */
    mov    16(%rsp), %rdi             /* Ax */
    mov    32(%rsp), %rsi             /* b */
    mov    (%rsp), %rdx               /* n */
    lea    (%rdi,%rdx,8), %r8         /* r = work + n */
    lea    (%r8,%rdx,8), %r9          /* p = work + 2n */
    call   .Linit
    vmovsd %xmm0, 40(%rsp)            /* rr */

    mov    24(%rsp), %rcx
    test   %rcx, %rcx
    je     .Ldone
    vxorpd %xmm1, %xmm1, %xmm1
    vucomisd %xmm0, %xmm1             /* rr == 0 means already converged */
    je     .Ldone

.Lloop:
    /* ---- Ap = A p, with p = work + 2n, Ap = work ---------------------- */
    mov    (%rsp), %rax
    shl    $4, %rax                   /* 16n bytes */
    mov    16(%rsp), %rsi
    lea    (%rsi,%rax), %rdi          /* src = p = work + 2n */
    mov    16(%rsp), %rsi             /* dst = work */
    call   .Lap

    /* ---- pAp = p . Ap -------------------------------------------------- */
    mov    16(%rsp), %rdi             /* Ap */
    mov    (%rsp), %rax
    mov    %rax, %rdx                 /* n */
    lea    (%rdi,%rax,8), %rsi
    lea    (%rsi,%rax,8), %rsi        /* p = work + 2n */
    call   .Ldot                      /* xmm0 = pAp */
    vxorpd %xmm1, %xmm1, %xmm1
    vucomisd %xmm0, %xmm1             /* pAp == 0 means p == 0: return 0 */
    jne    1f
    vxorpd %xmm0, %xmm0, %xmm0
    jmp    .Ldone
1:
    /* ---- alpha = rr / pAp ---------------------------------------------- */
    vmovsd 40(%rsp), %xmm1
    vdivsd %xmm0, %xmm1, %xmm3

    /* ---- x += alpha p ;  r -= alpha Ap ---------------------------------- */
    vmovaps %xmm3, %xmm0
    mov    16(%rsp), %rax             /* work */
    mov    %rax, %rsi                 /* Ap = work */
    mov    (%rsp), %r8                /* n */
    lea    (%rsi,%r8,8), %rcx         /* r = work + n */
    lea    (%rcx,%r8,8), %rdi         /* p = work + 2n */
    mov    8(%rsp), %rdx              /* x */
    call   .Lfupd

    /* ---- rrn = r . r ---------------------------------------------------- */
    mov    16(%rsp), %rdi
    mov    (%rsp), %rax
    mov    %rax, %rdx
    lea    (%rdi,%rax,8), %rdi        /* r */
    mov    %rdi, %rsi
    call   .Ldot                      /* xmm0 = rrn */

    /* ---- beta = rrn / rr ;  rr = rrn ------------------------------------ */
    vmovsd 40(%rsp), %xmm1
    vdivsd %xmm1, %xmm0, %xmm3        /* xmm3 = rrn / rrold */
    vmovsd %xmm0, 40(%rsp)

    /* ---- p = r + beta p -------------------------------------------------- */
    vmovaps %xmm3, %xmm0
    mov    16(%rsp), %rsi             /* work */
    mov    (%rsp), %rdx               /* n */
    lea    (%rsi,%rdx,8), %rdi        /* r */
    lea    (%rdi,%rdx,8), %rsi        /* p */
    call   .Lpupd

    decq   24(%rsp)
    jne    .Lloop
    vmovsd 40(%rsp), %xmm0            /* return final r.r */

.Ldone:
    vzeroupper
    add    $64, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

/* ---------------------------------------------------------------------------
 * Constant pool: 6.0 broadcast across one ymm register.
 * ------------------------------------------------------------------------- */
    .section .rodata
    .balign 32
.Lsix:
    .double 6.0, 6.0, 6.0, 6.0

    .text
    .size   cg, .-cg
