/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Conjugate gradient on an nx x ny x nz grid with the 7-point stencil
 *     A(u)[i,j,k] = 6u[i,j,k] - u[i-1,j,k] - u[i+1,j,k]
 *                             - u[i,j-1,k] - u[i,j+1,k]
 *                             - u[i,j,k-1] - u[i,j,k+1]
 * (neighbours outside the grid are simply omitted),
 * point (i,j,k) stored at index (i*ny + j)*nz + k.
 *
 * Scratch layout inside work (n = nx*ny*nz doubles):
 *     work[0  .. n-1  ] : q   (A(*) target)
 *     work[n  .. 2n-1 ] : r = b - A(x)
 *     work[2n .. 3n-1 ] : p
 *
 * cg's stack frame (rsp-relative, after prologue):
 *      0: nx     8: ny    16: nz    24: n    32: b
 *     40: x     48: work 56: rr    64: pq   72: beta    80: rr_new
 *
 * The 7-point stencil is an internal subroutine .Lstencil (no external
 * calls); it reads nx/ny/nz through %rbp, which is set to cg's own rsp
 * via the fixed-size frame.
 *
 * Per-iteration vector updates:
 *     x += alpha*p          (AXPY_PLUS)
 *     r -= alpha*q          (AXPY_MINUS)
 *     p  = r + beta*p_old   (P_UPDATE -- coefficient applies to OLD p)
 *
 * GNU as, AT&T syntax, x86-64 System V.  Uses only SSE2/AVX1.
 */

    .text
    .p2align 4
    .globl  cg
    .type   cg, @function

/* ---- DOT a, b_, ret :  [ret](%rsp) = a.b   (n is at 24(%rsp)) ---- */
.macro  DOT a, b_, ret
    mov     \a, %rsi
    mov     \b_, %rdi
    mov     24(%rsp), %rcx
    vxorpd  %ymm1, %ymm1, %ymm1        /* vector accumulator */
    vxorpd  %xmm3, %xmm3, %xmm3        /* scalar accumulator */
301:
    cmp     $4, %rcx
    jl      302f
    vmovupd (%rsi), %ymm0
    vmulpd  (%rdi), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    add     $32, %rsi
    add     $32, %rdi
    sub     $4, %rcx
    jmp     301b
302:
    test    %rcx, %rcx
    jz      303f
    vmovsd  (%rsi), %xmm0
    vmulsd  (%rdi), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm3, %xmm3
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jmp     302b
303:
    vextractf128 $1, %ymm1, %xmm2      /* [d2,d3] */
    vaddpd  %xmm2, %xmm1, %xmm1        /* [d0+d2, d1+d3] */
    vhaddpd %xmm1, %xmm1, %xmm2        /* total sum in low lane */
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, \ret(%rsp)
.endm

/* ---- AXPY_PLUS dst, src :  dst[i] += a*src[i],  a in %ymm2 ------------ */
.macro  AXPY_PLUS dst, src
    mov     \dst, %rsi
    mov     \src, %rdi
    mov     24(%rsp), %rcx
401:
    cmp     $4, %rcx
    jl      402f
    vmovupd (%rdi), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0
    vaddpd  (%rsi), %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    add     $32, %rdi
    sub     $4, %rcx
    jmp     401b
402:
    test    %rcx, %rcx
    jz      403f
    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  (%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jmp     402b
403:
.endm

/* ---- AXPY_MINUS dst, src :  dst[i] -= a*src[i],  a in %ymm2 ----------- */
.macro  AXPY_MINUS dst, src
    mov     \dst, %rsi
    mov     \src, %rdi
    mov     24(%rsp), %rcx
501:
    cmp     $4, %rcx
    jl      502f
    vmovupd (%rdi), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0        /* a*src */
    vmovupd (%rsi), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1        /* dst - a*src */
    vmovupd %ymm1, (%rsi)
    add     $32, %rsi
    add     $32, %rdi
    sub     $4, %rcx
    jmp     501b
502:
    test    %rcx, %rcx
    jz      503f
    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vmovsd  (%rsi), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jmp     502b
503:
.endm

/* ---- P_UPDATE dst, src :  dst[i] = src[i] + a*dst[i],  a in %ymm2 ------
 * (the coefficient multiplies the CURRENT dst = old p, not src!)
 * NOTE: dst = memory in %rsi, so the memory operand goes first to be
 * the multiplicand in Intel-syntax order (src1 must be a register). */
.macro  P_UPDATE dst, src
    mov     \dst, %rsi
    mov     \src, %rdi
    mov     24(%rsp), %rcx
701:
    cmp     $4, %rcx
    jl      702f
    vmulpd  (%rsi), %ymm2, %ymm0       /* a * p_old */
    vaddpd  (%rdi), %ymm0, %ymm0       /* + r */
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    add     $32, %rdi
    sub     $4, %rcx
    jmp     701b
702:
    test    %rcx, %rcx
    jz      703f
    vmulsd  (%rsi), %xmm2, %xmm0       /* a * p_old */
    vaddsd  (%rdi), %xmm0, %xmm0       /* + r */
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jmp     702b
703:
.endm

/* ---- SUBTRACT dst, a, b_ :  dst[i] = a[i] - b_[i] ---------------------- */
.macro  SUBTRACT dst, a, b_
    mov     \a, %rsi
    mov     \b_, %rdi
    mov     \dst, %r8
    mov     24(%rsp), %rcx
201:
    cmp     $4, %rcx
    jl      202f
    vmovupd (%rsi), %ymm0
    vsubpd  (%rdi), %ymm0, %ymm0
    vmovupd %ymm0, (%r8)
    add     $32, %rsi
    add     $32, %rdi
    add     $32, %r8
    sub     $4, %rcx
    jmp     201b
202:
    test    %rcx, %rcx
    jz      203f
    vmovsd  (%rsi), %xmm0
    vsubsd  (%rdi), %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)
    add     $8, %rsi
    add     $8, %rdi
    add     $8, %r8
    dec     %rcx
    jmp     202b
203:
.endm

/* ---- COPY dst, src :  dst[i] = src[i] ---------------------------------- */
.macro  COPY dst, src
    mov     \dst, %rsi
    mov     \src, %rdi
    mov     24(%rsp), %rcx
601:
    cmp     $4, %rcx
    jl      602f
    vmovupd (%rdi), %ymm0
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    add     $32, %rdi
    sub     $4, %rcx
    jmp     601b
602:
    test    %rcx, %rcx
    jz      603f
    vmovsd  (%rdi), %xmm0
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jmp     602b
603:
.endm

cg:
    mov     8(%rsp), %rax            /* 7th argument: work */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $88, %rsp

    mov     %rdi, (%rsp)             /* nx */
    mov     %rsi, 8(%rsp)            /* ny */
    mov     %rdx, 16(%rsp)           /* nz */
    imul    %rsi, %rdi               /* nx*ny */
    imul    %rdx, %rdi               /* n = nx*ny*nz */
    mov     %rdi, 24(%rsp)           /* n */
    mov     %r8, 32(%rsp)            /* b */
    mov     %r9, 40(%rsp)            /* x */
    mov     %rax, 48(%rsp)           /* work */

    mov     %rcx, %rbx               /* iters (persistent) */
    mov     %r9,  %r15               /* x    (persistent) */
    mov     %rax, %r12               /* q = work        */
    lea     (%rax,%rdi,8), %r13      /* r = work +   n  */
    lea     (%r13,%rdi,8), %r14      /* p = work + 2n   */

    /* q = A(x) */
    mov     %r15, %r10
    mov     %r12, %r11
    call    .Lstencil

    /* r = b - q */
    SUBTRACT %r13, 32(%rsp), %r12
    /* p = r */
    COPY    %r14, %r13
    /* rr = r.r */
    DOT     %r13, %r13, 56

    test    %rbx, %rbx
    jz      .Ldone
.Liter:
    /* q = A(p) */
    mov     %r14, %r10
    mov     %r12, %r11
    call    .Lstencil

    DOT     %r14, %r12, 64           /* pq = p.q */

    vmovsd  56(%rsp), %xmm0
    vdivsd  64(%rsp), %xmm0, %xmm0   /* alpha = rr / pq */
    vmovddup %xmm0, %xmm2            /* xmm2 = [a, a] */
    vinsertf128 $1, %xmm2, %ymm2, %ymm2   /* ymm2 = [a,a,a,a] */

    AXPY_PLUS  %r15, %r14            /* x += alpha*p */
    AXPY_MINUS %r13, %r12            /* r -= alpha*q */

    DOT     %r13, %r13, 80           /* rr_new = r.r */

    vmovsd  80(%rsp), %xmm0
    vdivsd  56(%rsp), %xmm0, %xmm0   /* beta = rr_new / rr */
    vmovddup %xmm0, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2

    P_UPDATE   %r14, %r13            /* p = r + beta*p_old */

    vmovsd  80(%rsp), %xmm0
    vmovsd  %xmm0, 56(%rsp)          /* rr = rr_new */

    dec     %rbx
    jnz     .Liter
.Ldone:
    vmovsd  56(%rsp), %xmm0          /* return rr */
    add     $88, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

/* -----------------------------------------------------------------------
 * internal subroutine .Lstencil :  [r11] = A(u), u base in %r10.
 * Grid sizes are read from cg's frame through %rbp (= cg's rsp).
 *
 * Register map inside:
 *   rdi = nx, rsi = ny, rdx = nz, rcx = nz-1 (k+1 boundary limit)
 *   r8 = i counter, r9 = j counter, rax = scratch
 *   r10/r11 = current row start in u / out
 *   r12-r15 = rows (i,j-1), (i,j+1), (i-1,j), (i+1,j)
 *   ymm8  = 1.0 broadcast, ymm15 = 6.0 broadcast
 *   ymm10-13 = in-grid factor (1.0) or zero (0.0) for those neighbours
 *   xmm0/xmm1 = arithmetic temporaries
 *
 * Out-of-grid neighbours get a zero factor and the pointer is aimed at
 * the current row (always readable); 0.0 * finite = 0.0.
 * Clobbers: rax,rcx,rdx,rsi,rdi,r8-r11, xmm0,xmm1, ymm8,ymm10-15.
 * Preserves: rbx,rbp (via push/pop), r12-r15 (via push/pop).
 */
.Lstencil:
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    lea     48(%rsp), %rbp          /* rbp -> cg slot 0 (nx) */
    mov     0(%rbp), %rdi           /* nx */
    mov     8(%rbp), %rsi           /* ny */
    mov     16(%rbp), %rdx          /* nz */
    vbroadcastsd .LCsix(%rip), %ymm15  /* ymm15 = [6,6,6,6] */
    vbroadcastsd .LCone(%rip), %ymm8   /* ymm8  = [1,1,1,1] */
    lea     -1(%rdx), %rcx          /* rcx = nz - 1 */
    xor     %r8d, %r8d              /* i = 0 */
.Lrowloop:
    xor     %r9d, %r9d              /* j = 0 */
.Lcolloop:
    /* ---- neighbour (i, j-1) ---- */
    test    %r9, %r9
    jz      .Ljm0
    mov     %rdx, %rax              /* nz doubles down one row */
    shl     $3, %rax
    mov     %r10, %r12
    sub     %rax, %r12
    vmovapd %ymm8, %ymm10           /* factor 1.0 */
    jmp     .Ljp
.Ljm0:
    mov     %r10, %r12
    vxorpd  %ymm10, %ymm10, %ymm10  /* factor 0.0 */
.Ljp:
    /* ---- neighbour (i, j+1) ---- */
    lea     1(%r9), %rax
    cmp     %rsi, %rax
    jge     .Ljp0
    lea     (%r10,%rdx,8), %r13
    vmovapd %ymm8, %ymm11
    jmp     .Lim
.Ljp0:
    mov     %r10, %r13
    vxorpd  %ymm11, %ymm11, %ymm11
.Lim:
    /* ---- neighbour (i-1, j) ---- */
    test    %r8, %r8
    jz      .Lim0
    mov     %rsi, %rax              /* ny*nz doubles up one layer */
    imul    %rdx, %rax
    shl     $3, %rax
    mov     %r10, %r14
    sub     %rax, %r14
    vmovapd %ymm8, %ymm12
    jmp     .Lip
.Lim0:
    mov     %r10, %r14
    vxorpd  %ymm12, %ymm12, %ymm12
.Lip:
    /* ---- neighbour (i+1, j) ---- */
    lea     1(%r8), %rax
    cmp     %rdi, %rax
    jge     .Lip0
    mov     %rsi, %rax
    imul    %rdx, %rax
    shl     $3, %rax
    mov     %r10, %r15
    add     %rax, %r15
    vmovapd %ymm8, %ymm13
    jmp     .Lkloop
.Lip0:
    mov     %r10, %r15
    vxorpd  %ymm13, %ymm13, %ymm13
.Lkloop:
    xor     %eax, %eax              /* k = 0 */
.Lkeach:
    vmovsd  (%r10,%rax,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0    /* 6*u[k] */
    test    %rax, %rax
    jz      .Ls1
    vsubsd  -8(%r10,%rax,8), %xmm0, %xmm0   /* - u[i,j,k-1] */
.Ls1:
    cmp     %rcx, %rax
    jge     .Ls2
    vsubsd  8(%r10,%rax,8), %xmm0, %xmm0    /* - u[i,j,k+1] */
.Ls2:
    vmulsd  (%r12,%rax,8), %xmm10, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0     /* - f_jm * u[i,j-1,k] */
    vmulsd  (%r13,%rax,8), %xmm11, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0     /* - f_jp * u[i,j+1,k] */
    vmulsd  (%r14,%rax,8), %xmm12, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0     /* - f_im * u[i-1,j,k] */
    vmulsd  (%r15,%rax,8), %xmm13, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0     /* - f_ip * u[i+1,j,k] */
    vmovsd  %xmm0, (%r11,%rax,8)
    inc     %rax
    cmp     %rdx, %rax
    jl      .Lkeach
.Lnextrow:
    /* advance to next row: this lands (i,j+1) and, after the last j
       of a layer, exactly on row (i+1, 0) */
    lea     (%r10,%rdx,8), %r10
    lea     (%r11,%rdx,8), %r11
    inc     %r9
    cmp     %rsi, %r9
    jl      .Lcolloop
    inc     %r8
    cmp     %rdi, %r8
    jl      .Lrowloop

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .size   cg, .-cg

    .section .rodata
    .align 16
.LCone:
    .quad   0x3ff0000000000000       /* 1.0 */
.LCsix:
    .quad   0x4018000000000000       /* 6.0 */

    .section .note.GNU-stack,"",@progbits
