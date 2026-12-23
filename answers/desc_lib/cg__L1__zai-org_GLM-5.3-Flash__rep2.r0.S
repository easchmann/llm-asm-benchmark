/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Conjugate gradient on an nx x ny x nz grid with the 7-point stencil
 *     A(u)[i,j,k] = 6u[i,j,k] - (in-grid neighbours)
 * point (i,j,k) is at index (i*ny + j)*nz + k.
 *
 * Scratch layout (n = nx*ny*nz):
 *     work[0  .. n-1  ] : q
 *     work[n  .. 2n-1 ] : r
 *     work[2n .. 3n-1 ] : p
 *
 * GNU as, AT&T syntax, x86-64 System V.  Uses only SSE2 + AVX
 * (no AVX-512, no FMA3).
 *
 * Stack frame slots (rsp-relative inside cg):
 *   0:nx  8:ny  16:nz  24:sdx(=ny*nz)  32:n  40:b  48:x  56:work
 *   64:rr  72:pq / alpha / beta  80:rr_new
 */

    .text
    .p2align 4
    .globl  cg
    .type   cg, @function

/* ---- macro DOT srcA, srcB, slot :
       [slot](%rsp) = sum_i srcA[i]*srcB[i] over n elements ---- */
.macro  DOT srcA, srcB, slot
    mov     \srcA, %rsi
    mov     \srcB, %rdi
    mov     32(%rsp), %rcx            /* n */
    vxorpd  %ymm1, %ymm1, %ymm1       /* vector accumulator */
    vxorpd  %xmm3, %xmm3, %xmm3       /* scalar accumulator */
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
    vhaddpd %xmm1, %xmm1, %xmm4       /* d0+d1 */
    vextractf128 $1, %ymm1, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2       /* d2+d3 */
    vaddsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, \slot(%rsp)
.endm

/* ---- macro AXPY_ADD dst, src :  dst[i] += a*src[i],  a broadcast in %ymm2 --- */
.macro  AXPY_ADD dst, src
    mov     \dst, %rsi
    mov     \src, %rdi
    mov     32(%rsp), %rcx            /* n */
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

/* ---- macro AXPY_SUB dst, src :  dst[i] -= a*src[i],  a broadcast in %ymm2 --- */
.macro  AXPY_SUB dst, src
    mov     \dst, %rsi
    mov     \src, %rdi
    mov     32(%rsp), %rcx            /* n */
501:
    cmp     $4, %rcx
    jl      502f
    vmovupd (%rdi), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0      /* a*src */
    vmovupd (%rsi), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm0      /* dst - a*src */
    vmovupd %ymm0, (%rsi)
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
    vsubsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%rsi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jmp     502b
503:
.endm

/* ---- macro STENCIL uR, oR :  oR[i] = A(uR)[i]
 *
 * Inlined twice into cg.  Reads nx, ny, nz, sdx from the cg frame
 * (with 5 pushes the frame sits 40 bytes above rsp).  uR/oR are
 * preserved; clobbers rax,rcx,rdx,rsi,rdi,r9,r10,r11,r12-r15,rbp
 * and xmm0,xmm1 plus ymm10-ymm15 internally (all restored).
 *
 * Register map inside the macro:
 *   r10/r11 : current row start in u / out
 *   r12-r15 : u(i,j-1,.), u(i,j+1,.), u(i-1,j,.), u(i+1,j,.)
 *   ymm11-14 : 1.0 (= neighbour present) or 0.0 (= outside grid)
 *   ymm15 = 6.0, ymm10 = broadcast placeholder for 1.0
 *   rbp = i counter, r9 = j counter, rdx = nz, rsi = ny, rdi = nx
 *   rax = k-offset in bytes, rcx = loop limit
 * Missing neighbours are neutralised by multiplying with 0.0
 * (the pointer is then aimed at the current row, always readable).
 */
.macro  STENCIL uR, oR
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     \uR, %r10
    mov     \oR, %r11
    mov     40(%rsp), %rdi           /* nx  (slot 0 + 5 pushes) */
    mov     48(%rsp), %rsi           /* ny  (slot 8) */
    mov     56(%rsp), %rdx           /* nz  (slot 16); sdy == nz */
    vmovddup .LCsix(%rip), %ymm15
    vmovddup .LCone(%rip), %ymm10
    xor     %ebp, %ebp               /* i = 0 */
1:
    xor     %r9, %r9                 /* j = 0 */
2:
    /* pointer to u(i,j-1,.) and its factor */
    test    %r9, %r9
    jnz     3f
    mov     %r10, %r12
    vxorpd  %ymm11, %ymm11, %ymm11
    jmp     4f
3:
    mov     %r10, %r12
    mov     %rdx, %rcx
    shl     $3, %rcx
    sub     %rcx, %r12
    vmovapd %ymm10, %ymm11
4:
    /* pointer to u(i,j+1,.) */
    lea     1(%r9), %rax
    cmp     %rsi, %rax
    jge     5f
    lea     (%r10,%rdx,8), %r13
    vmovapd %ymm10, %ymm12
    jmp     6f
5:
    mov     %r10, %r13
    vxorpd  %ymm12, %ymm12, %ymm12
6:
    /* pointer to u(i-1,j,.) */
    test    %rbp, %rbp
    jnz     7f
    mov     %r10, %r14
    vxorpd  %ymm13, %ymm13, %ymm13
    jmp     8f
7:
    mov     64(%rsp), %rcx           /* sdx (slot 24) */
    shl     $3, %rcx
    mov     %r10, %r14
    sub     %rcx, %r14
    vmovapd %ymm10, %ymm13
8:
    /* pointer to u(i+1,j,.) */
    lea     1(%rbp), %rax
    cmp     %rdi, %rax
    jge     9f
    mov     64(%rsp), %rcx
    shl     $3, %rcx
    mov     %r10, %r15
    add     %rcx, %r15
    vmovapd %ymm10, %ymm14
    jmp     10f
9:
    mov     %r10, %r15
    vxorpd  %ymm14, %ymm14, %ymm14
10:
    /* ---- k = 0 ---- */
    vmovsd  (%r10), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    cmp     $1, %rdx
    jle     11f                      /* nz == 1: no k-neighbours */
    vsubsd  8(%r10), %xmm0, %xmm0    /* - u[i,j,k+1] */
11:
    vmulsd  (%r12), %xmm11, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  (%r13), %xmm12, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  (%r14), %xmm13, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  (%r15), %xmm14, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)

    /* ---- k = 1 .. nz-2 : full AVX chunks ---- */
    lea     -40(,%rdx,8), %rcx       /* limit: (nz-5)*8 */
    mov     $8, %rax
12:
    cmp     %rcx, %rax
    jg      13f
    vmovupd (%r10,%rax), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0     /* 6u */
    vsubpd  -8(%r10,%rax), %ymm0, %ymm0   /* - u[k-1] */
    vsubpd  8(%r10,%rax), %ymm0, %ymm0    /* - u[k+1] */
    vmulpd  (%r12,%rax), %ymm11, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmulpd  (%r13,%rax), %ymm12, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmulpd  (%r14,%rax), %ymm13, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmulpd  (%r15,%rax), %ymm14, %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax)
    add     $32, %rax
    jmp     12b

13:
    /* ---- scalar remainder of the interior ---- */
    lea     -16(,%rdx,8), %rcx       /* limit: (nz-2)*8 */
14:
    cmp     %rcx, %rax
    jg      15f
    vmovsd  (%r10,%rax), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vsubsd  -8(%r10,%rax), %xmm0, %xmm0
    vsubsd  8(%r10,%rax), %xmm0, %xmm0
    vmulsd  (%r12,%rax), %xmm11, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  (%r13,%rax), %xmm12, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  (%r14,%rax), %xmm13, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  (%r15,%rax), %xmm14, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax)
    add     $8, %rax
    jmp     14b

15:
    /* ---- k = nz-1 (only if nz > 1) ---- */
    cmp     $1, %rdx
    jle     16f
    lea     -8(,%rdx,8), %rax
    vmovsd  (%r10,%rax), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vsubsd  -8(%r10,%rax), %xmm0, %xmm0   /* - u[k-1] */
    vmulsd  (%r12,%rax), %xmm11, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  (%r13,%rax), %xmm12, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  (%r14,%rax), %xmm13, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmulsd  (%r15,%rax), %xmm14, %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax)

16:
    /* advance to the next row; the final j-advance of each i-slice
       already lands r10/r11 exactly on row (i+1, 0)            */
    lea     (%r10,%rdx,8), %r10      /* + sdy bytes */
    lea     (%r11,%rdx,8), %r11
    inc     %r9
    cmp     %rsi, %r9
    jl      2b
    inc     %rbp
    cmp     %rdi, %rbp
    jl      1b

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
.endm

cg:
    mov     8(%rsp), %r10            /* 7th argument: work */
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $88, %rsp

    mov     %rdi, (%rsp)             /* nx */
    mov     %rsi, 8(%rsp)            /* ny */
    mov     %rdx, 16(%rsp)           /* nz */
    imul    %rdx, %rsi               /* ny*nz */
    mov     %rsi, 24(%rsp)           /* sdx */
    imul    %rsi, %rdi               /* n = nx*ny*nz */
    mov     %rdi, 32(%rsp)           /* n */
    mov     %r8, 40(%rsp)            /* b */
    mov     %r9, 48(%rsp)            /* x */
    mov     %r10, 56(%rsp)           /* work */
    mov     %r9, %r15                /* x (persistent) */
    mov     %rcx, %rbx               /* iters (persistent) */
    mov     %r10, %r12               /* q = work        */
    lea     (%r10,%rdi,8), %r13      /* r = work + n    */
    lea     (%r13,%rdi,8), %r14      /* p = work + 2n   */

    /* q = A(x) */
    STENCIL %r15, %r12

    /* r = b - q */
    mov     40(%rsp), %rsi           /* b */
    mov     %r12, %rdi               /* q */
    mov     %r13, %r8                /* r */
    mov     32(%rsp), %rcx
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
    /* p = r */
    mov     %r13, %rsi
    mov     %r14, %rdi
    mov     32(%rsp), %rcx
601:
    cmp     $4, %rcx
    jl      602f
    vmovupd (%rsi), %ymm0
    vmovupd %ymm0, (%rdi)
    add     $32, %rsi
    add     $32, %rdi
    sub     $4, %rcx
    jmp     601b
602:
    test    %rcx, %rcx
    jz      603f
    vmovsd  (%rsi), %xmm0
    vmovsd  %xmm0, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jmp     602b
603:
    DOT     %r13, %r13, 64           /* rr = r.r */

    test    %rbx, %rbx
    jz      .Ldone
.Liter:
    STENCIL %r14, %r12               /* q = A(p) */
    DOT     %r14, %r12, 72           /* pq = p.q */

    vmovsd  64(%rsp), %xmm0
    vdivsd  72(%rsp), %xmm0, %xmm0   /* alpha = rr / pq */
    vmovsd  %xmm0, 72(%rsp)
    vmovddup 72(%rsp), %ymm2

    AXPY_ADD %r15, %r14              /* x += alpha*p */
    AXPY_SUB %r13, %r12              /* r -= alpha*q */

    DOT     %r13, %r13, 80           /* rr_new = r.r */

    vmovsd  80(%rsp), %xmm0
    vdivsd  64(%rsp), %xmm0, %xmm0   /* beta = rr_new / rr */
    vmovsd  %xmm0, 72(%rsp)
    vmovddup 72(%rsp), %ymm2

    /* p = r + beta*p */
    mov     %r13, %rsi               /* r */
    mov     %r14, %rdi               /* p */
    mov     32(%rsp), %rcx
611:
    cmp     $4, %rcx
    jl      612f
    vmovupd (%rdi), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0      /* beta*p */
    vaddpd  (%rsi), %ymm0, %ymm0     /* + r */
    vmovupd %ymm0, (%rdi)
    add     $32, %rsi
    add     $32, %rdi
    sub     $4, %rcx
    jmp     611b
612:
    test    %rcx, %rcx
    jz      613f
    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm2, %xmm0, %xmm0
    vaddsd  (%rsi), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    add     $8, %rsi
    add     $8, %rdi
    dec     %rcx
    jmp     612b
613:
    vmovsd  80(%rsp), %xmm0
    vmovsd  %xmm0, 64(%rsp)          /* rr = rr_new */

    dec     %rbx
    jnz     .Liter
.Ldone:
    vmovsd  64(%rsp), %xmm0          /* return rr */
    add     $88, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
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
