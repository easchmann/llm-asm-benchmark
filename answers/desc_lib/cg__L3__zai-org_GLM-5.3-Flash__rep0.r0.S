/* call-id: 581432 */
/*
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * Unpreconditioned conjugate gradient for the 3D 7-point Laplacian
 * (6*u - sum of 6 neighbours, outside grid counts as zero).
 *
 * work layout (n = nx*ny*nz):
 *   work[0     .. n-1    ] : Ap  (scratch for A*p)
 *   work[n     .. 2n-1   ] : r   (residual)
 *   work[2n    .. 3n-1   ] : p   (search direction)
 *
 * Register conventions inside cg:
 *   rbx = work, r12 = x, r13 = b, r14 = n, r15 = iters (countdown)
 */

        .text
        .globl  cg
        .type   cg, @function
        .p2align 4

        /* frame slots inside cg (rbp-relative rsp offsets) */
        .set    SNX,    0
        .set    SNY,    8
        .set    SNZ,    16
        .set    SNYZ,   24
        .set    SRR,    32
        .set    SALPHA, 40
        .set    SBETA,  48
        .set    MSRC,   56
        .set    MDST,   64
        .set    SDOT,   72
        .set    SNZM1,  80

        /* rcx = n>>2 (vector chunks), r8 = n&3 (tail) */
        .macro VCOUNT
                mov     %r14, %rcx
                shr     $2, %rcx
                mov     %r14, %r8
                and     $3, %r8d
        .endm

        /* horizontal sum: ymm3 lanes + scalar xmm4 accumulator -> xmm3 */
        .macro HSUM
                vextractf128 $1, %ymm3, %xmm1
                vaddpd       %xmm1, %xmm3, %xmm3
                vpermilpd    $1, %xmm3, %xmm2
                vaddsd       %xmm2, %xmm3, %xmm3
                vaddsd       %xmm4, %xmm3, %xmm3
        .endm

cg:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $96, %rsp

        mov     %rdi, SNX(%rsp)
        mov     %rsi, SNY(%rsp)
        mov     %rdx, SNZ(%rsp)
        mov     %rsi, %rax
        imul    %rdx, %rax
        mov     %rax, SNYZ(%rsp)
        imul    %rdi, %rax              /* n = nx*ny*nz */
        mov     %rax, %r14
        mov     %rcx, %r15              /* iters */
        mov     %r8, %r13               /* b */
        mov     %r9, %r12               /* x */
        mov     152(%rsp), %rbx         /* work */

        /* ---- Ap = A*x ; r = b - Ap ; rr = r.r ; p = r ---- */
        mov     %r12, %r10
        mov     %rbx, %r11
        call    cg_matvec

        /* r = b - Ap, accumulate rr */
        mov     %r13, %r10
        mov     %rbx, %r11
        mov     %r14, %rax
        shl     $3, %rax
        mov     %rbx, %rsi
        add     %rax, %rsi              /* r region = work + 8n */
        VCOUNT
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %xmm4, %xmm4, %xmm4
        test    %rcx, %rcx
        jz      .Lr_t
.Lr_v:
        vmovupd (%r10), %ymm0
        vsubpd  (%r11), %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)
        vmulpd  %ymm0, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm3, %ymm3
        add     $32, %r10
        add     $32, %r11
        add     $32, %rsi
        dec     %rcx
        jnz     .Lr_v
.Lr_t:
        test    %r8, %r8
        jz      .Lr_d
.Lr_l:
        vmovsd  (%r10), %xmm0
        vsubsd  (%r11), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        vmulsd  %xmm0, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm4, %xmm4
        add     $8, %r10
        add     $8, %r11
        add     $8, %rsi
        dec     %r8
        jnz     .Lr_l
.Lr_d:
        HSUM
        vmovsd  %xmm3, SRR(%rsp)

        /* p = r */
        mov     %r14, %rax
        shl     $3, %rax
        mov     %rbx, %rsi
        add     %rax, %rsi
        add     %rax, %rax
        mov     %rbx, %rdi
        add     %rax, %rdi
        VCOUNT
        test    %rcx, %rcx
        jz      .Lc_t
.Lc_v:
        vmovupd (%rsi), %ymm0
        vmovupd %ymm0, (%rdi)
        add     $32, %rsi
        add     $32, %rdi
        dec     %rcx
        jnz     .Lc_v
.Lc_t:
        test    %r8, %r8
        jz      .Lc_d
.Lc_l:
        vmovsd  (%rsi), %xmm0
        vmovsd  %xmm0, (%rdi)
        add     $8, %rsi
        add     $8, %rdi
        dec     %r8
        jnz     .Lc_l
.Lc_d:
        test    %r15, %r15
        jz      .Ldone

.LIter:
        /* rr == 0 -> converged, stop iterating */
        vmovsd  SRR(%rsp), %xmm0
        vpxor   %xmm1, %xmm1, %xmm1
        vucomisd %xmm1, %xmm0
        je      .Ldone

        /* (a) Ap = A*p */
        mov     %r14, %rax
        shl     $4, %rax
        mov     %rbx, %r10
        add     %rax, %r10              /* p region = work + 16n */
        mov     %rbx, %r11
        call    cg_matvec

        /* (b) dot = p.Ap */
        mov     %r14, %rax
        shl     $4, %rax
        mov     %rbx, %rsi
        add     %rax, %rsi
        mov     %rbx, %r11
        VCOUNT
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %xmm4, %xmm4, %xmm4
        test    %rcx, %rcx
        jz      .Ld_t
.Ld_v:
        vmovupd (%rsi), %ymm0
        vmulpd  (%r11), %ymm0, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3
        add     $32, %rsi
        add     $32, %r11
        dec     %rcx
        jnz     .Ld_v
.Ld_t:
        test    %r8, %r8
        jz      .Ld_d
.Ld_l:
        vmovsd  (%rsi), %xmm0
        vmulsd  (%r11), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm4, %xmm4
        add     $8, %rsi
        add     $8, %r11
        dec     %r8
        jnz     .Ld_l
.Ld_d:
        HSUM
        vmovsd  %xmm3, SDOT(%rsp)

        /* alpha = r.r / p.Ap */
        vmovsd  SRR(%rsp), %xmm0
        vdivsd  SDOT(%rsp), %xmm0, %xmm0
        vmovsd  %xmm0, SALPHA(%rsp)
        vbroadcastsd SALPHA(%rsp), %ymm6

        /* (c) x += alpha*p ; r -= alpha*Ap ; rr = r.r */
        mov     %r12, %rdi
        mov     %r14, %rax
        shl     $3, %rax
        mov     %rbx, %rsi
        add     %rax, %rsi
        mov     %rbx, %r10
        add     %rax, %rax
        mov     %rbx, %rdx
        add     %rax, %rdx
        VCOUNT
        vpxor   %ymm3, %ymm3, %ymm3
        vpxor   %xmm4, %xmm4, %xmm4
        test    %rcx, %rcx
        jz      .Lu_t
.Lu_v:
        vmovupd (%rdx), %ymm0             /* p   */
        vmulpd  %ymm6, %ymm0, %ymm1       /* a*p */
        vmovupd (%rdi), %ymm2             /* x   */
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rdi)
        vmovupd (%r10), %ymm2             /* Ap  */
        vmulpd  %ymm6, %ymm2, %ymm2       /* a*Ap*/
        vmovupd (%rsi), %ymm5             /* r   */
        vsubpd  %ymm2, %ymm5, %ymm5
        vmovupd %ymm5, (%rsi)
        vmulpd  %ymm5, %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3
        add     $32, %rdi
        add     $32, %rsi
        add     $32, %r10
        add     $32, %rdx
        dec     %rcx
        jnz     .Lu_v
.Lu_t:
        test    %r8, %r8
        jz      .Lu_d
.Lu_l:
        vmovsd  (%rdx), %xmm0
        vmulsd  SALPHA(%rsp), %xmm0, %xmm1
        vmovsd  (%rdi), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdi)
        vmovsd  (%r10), %xmm2
        vmulsd  SALPHA(%rsp), %xmm2, %xmm2
        vmovsd  (%rsi), %xmm5
        vsubsd  %xmm2, %xmm5, %xmm5
        vmovsd  %xmm5, (%rsi)
        vmulsd  %xmm5, %xmm5, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        add     $8, %rdi
        add     $8, %rsi
        add     $8, %r10
        add     $8, %rdx
        dec     %r8
        jnz     .Lu_l
.Lu_d:
        vmovsd  SRR(%rsp), %xmm6          /* previous rr */
        HSUM                              /* xmm3 = new r.r */
        vmovsd  %xmm3, SRR(%rsp)
        vdivsd  %xmm6, %xmm3, %xmm3       /* beta = new/old */
        vmovsd  %xmm3, SBETA(%rsp)
        vbroadcastsd SBETA(%rsp), %ymm6

        /* (d) p = r + beta*p */
        mov     %r14, %rax
        shl     $3, %rax
        mov     %rbx, %rsi
        add     %rax, %rsi
        add     %rax, %rax
        mov     %rbx, %rdx
        add     %rax, %rdx
        VCOUNT
        test    %rcx, %rcx
        jz      .Lp_t
.Lp_v:
        vmovupd (%rsi), %ymm0             /* r */
        vmovupd (%rdx), %ymm1             /* p */
        vmulpd  %ymm6, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdx)
        add     $32, %rsi
        add     $32, %rdx
        dec     %rcx
        jnz     .Lp_v
.Lp_t:
        test    %r8, %r8
        jz      .Lp_d
.Lp_l:
        vmovsd  (%rsi), %xmm0
        vmovsd  (%rdx), %xmm1
        vmulsd  SBETA(%rsp), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)
        add     $8, %rsi
        add     $8, %rdx
        dec     %r8
        jnz     .Lp_l
.Lp_d:
        dec     %r15
        jnz     .LIter

.Ldone:
        vmovsd  SRR(%rsp), %xmm0
        vzeroupper
        add     $96, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   cg, .-cg

/*
 * Internal stencil routine.
 * Entry: r10 = src (byte pointer), r11 = dst (byte pointer)
 * Computes: dst[i] = 6*src[i] - src[neighbours]  over the whole grid.
 * Clobbers rax,rcx,rdx,rsi,rdi,r8-r11,rbp,xmm0-7 (keeps rbx,r12-r15).
 * Note: inside cg_matvec, cg's frame slots sit 8 bytes higher than in cg
 * (return address was pushed), hence the "+8" in all slot references.
 */
        .p2align 4
cg_matvec:
        mov     %r10, MSRC+8(%rsp)
        mov     %r11, MDST+8(%rsp)
        vmovsd  .Lsix(%rip), %xmm7
        vbroadcastsd %xmm7, %ymm7
        mov     SNZ+8(%rsp), %rax
        dec     %rax
        mov     %rax, SNZM1+8(%rsp)
        xor     %ecx, %ecx              /* i = 0 */
.mvi:
        xor     %edx, %edx              /* j = 0 */
.mvj:
        mov     %rcx, %rbp
        imul    SNY+8(%rsp), %rbp
        add     %rdx, %rbp
        imul    SNZ+8(%rsp), %rbp       /* rowbase = (i*ny + j)*nz */

        /* fast path if nz > 2 and all four i/j neighbours exist */
        cmpq    $2, SNZ+8(%rsp)
        jbe     .mvg
        test    %rcx, %rcx
        jz      .mvg
        mov     SNX+8(%rsp), %rax
        dec     %rax
        cmp     %rcx, %rax
        je      .mvg
        test    %rdx, %rdx
        jz      .mvg
        mov     SNY+8(%rsp), %rax
        dec     %rax
        cmp     %rdx, %rax
        je      .mvg

        /* ---------- fast path: fully interior row, 7-point stencil ------ */
        mov     MSRC+8(%rsp), %r9
        lea     (%r9,%rbp,8), %r9       /* src row base */
        mov     MDST+8(%rsp), %r8
        lea     (%r8,%rbp,8), %r8       /* dst row base */
        mov     SNYZ+8(%rsp), %rax
        shl     $3, %rax
        mov     %r9, %r10
        sub     %rax, %r10              /* i-1 row */
        mov     %r9, %r11
        add     %rax, %r11              /* i+1 row */
        mov     SNZ+8(%rsp), %rax
        shl     $3, %rax
        mov     %r9, %rsi
        sub     %rax, %rsi              /* j-1 row */
        mov     %r9, %rdi
        add     %rax, %rdi              /* j+1 row */

        /* point k = 0 */
        vmovsd  (%r9), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vsubsd  (%r10), %xmm0, %xmm0
        vsubsd  (%r11), %xmm0, %xmm0
        vsubsd  (%rsi), %xmm0, %xmm0
        vsubsd  (%rdi), %xmm0, %xmm0
        vsubsd  8(%r9), %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)
        add     $8, %r9
        add     $8, %r10
        add     $8, %r11
        add     $8, %rsi
        add     $8, %rdi
        add     $8, %r8

        /* interior k = 1 .. nz-2, 4 at a time (AVX) */
        mov     SNZ+8(%rsp), %rax
        sub     $2, %rax
        shr     $2, %rax
        test    %rax, %rax
        jz      .mvfs
.mvfv:
        vmovupd (%r9), %ymm4
        vmulpd  %ymm7, %ymm4, %ymm5       /* 6*u */
        vsubpd  -8(%r9), %ymm5, %ymm5     /* k-1 */
        vsubpd  8(%r9), %ymm5, %ymm5      /* k+1 */
        vsubpd  (%r10), %ymm5, %ymm5      /* i-1 */
        vsubpd  (%r11), %ymm5, %ymm5      /* i+1 */
        vsubpd  (%rsi), %ymm5, %ymm5      /* j-1 */
        vsubpd  (%rdi), %ymm5, %ymm5      /* j+1 */
        vmovupd %ymm5, (%r8)
        add     $32, %r9
        add     $32, %r10
        add     $32, %r11
        add     $32, %rsi
        add     $32, %rdi
        add     $32, %r8
        dec     %rax
        jnz     .mvfv
.mvfs:
        mov     SNZ+8(%rsp), %rax
        sub     $2, %rax
        and     $3, %rax
        jz      .mvfl
.mvft:
        vmovsd  (%r9), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vsubsd  (%r10), %xmm0, %xmm0
        vsubsd  (%r11), %xmm0, %xmm0
        vsubsd  (%rsi), %xmm0, %xmm0
        vsubsd  (%rdi), %xmm0, %xmm0
        vsubsd  -8(%r9), %xmm0, %xmm0
        vsubsd  8(%r9), %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)
        add     $8, %r9
        add     $8, %r10
        add     $8, %r11
        add     $8, %rsi
        add     $8, %rdi
        add     $8, %r8
        dec     %rax
        jnz     .mvft
.mvfl:
        /* point k = nz-1 (pointers now positioned there) */
        vmovsd  (%r9), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vsubsd  (%r10), %xmm0, %xmm0
        vsubsd  (%r11), %xmm0, %xmm0
        vsubsd  (%rsi), %xmm0, %xmm0
        vsubsd  (%rdi), %xmm0, %xmm0
        vsubsd  -8(%r9), %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)
        jmp     .mvnext

        /* ---------- generic path: rows touching the grid boundary -------- */
.mvg:
        mov     MSRC+8(%rsp), %r8
        lea     (%r8,%rbp,8), %r8       /* src row base (element k addressed as (%r8,k,8)) */
        mov     MDST+8(%rsp), %r9
        lea     (%r9,%rbp,8), %r9
        /* i-1 neighbour base, or NULL */
        test    %rcx, %rcx
        jz      .mvg_nim
        mov     MSRC+8(%rsp), %r10
        mov     %rbp, %rax
        sub     SNYZ+8(%rsp), %rax
        lea     (%r10,%rax,8), %r10
        jmp     .mvg_ip
.mvg_nim:
        xor     %r10d, %r10d
.mvg_ip:
        mov     SNX+8(%rsp), %rax
        dec     %rax
        cmp     %rcx, %rax
        je      .mvg_nip
        mov     MSRC+8(%rsp), %r11
        mov     %rbp, %rax
        add     SNYZ+8(%rsp), %rax
        lea     (%r11,%rax,8), %r11
        jmp     .mvg_jm
.mvg_nip:
        xor     %r11d, %r11d
.mvg_jm:
        test    %rdx, %rdx
        jz      .mvg_njm
        mov     MSRC+8(%rsp), %rsi
        mov     %rbp, %rax
        sub     SNZ+8(%rsp), %rax
        lea     (%rsi,%rax,8), %rsi
        jmp     .mvg_jp
.mvg_njm:
        xor     %esi, %esi
.mvg_jp:
        mov     SNY+8(%rsp), %rax
        dec     %rax
        cmp     %rdx, %rax
        je      .mvg_njp
        mov     MSRC+8(%rsp), %rdi
        mov     %rbp, %rax
        add     SNZ+8(%rsp), %rax
        lea     (%rdi,%rax,8), %rdi
        jmp     .mvg_go
.mvg_njp:
        xor     %edi, %edi
.mvg_go:
        mov     SNZ+8(%rsp), %rbp       /* nz as loop limit */
        xor     %eax, %eax              /* k = 0 */
.mvgp:
        vmovsd  (%r8,%rax,8), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        test    %rax, %rax
        jz      .mvg_s1
        vsubsd  -8(%r8,%rax,8), %xmm0, %xmm0    /* k-1 */
.mvg_s1:
        cmp     SNZM1+8(%rsp), %rax
        je      .mvg_s2
        vsubsd  8(%r8,%rax,8), %xmm0, %xmm0     /* k+1 */
.mvg_s2:
        test    %r10, %r10
        jz      .mvg_s3
        vsubsd  (%r10,%rax,8), %xmm0, %xmm0     /* i-1 */
.mvg_s3:
        test    %r11, %r11
        jz      .mvg_s4
        vsubsd  (%r11,%rax,8), %xmm0, %xmm0     /* i+1 */
.mvg_s4:
        test    %rsi, %rsi
        jz      .mvg_s5
        vsubsd  (%rsi,%rax,8), %xmm0, %xmm0     /* j-1 */
.mvg_s5:
        test    %rdi, %rdi
        jz      .mvg_s6
        vsubsd  (%rdi,%rax,8), %xmm0, %xmm0     /* j+1 */
.mvg_s6:
        vmovsd  %xmm0, (%r9,%rax,8)
        inc     %rax
        cmp     SNZM1+8(%rsp), %rax
        jbe     .mvgp

.mvnext:
        inc     %rdx
        cmp     %rdx, SNY+8(%rsp)
        ja      .mvj
        inc     %rcx
        cmp     %rcx, SNX+8(%rsp)
        ja      .mvi
        ret

        .section .rodata
        .p2align 3
.Lsix:
        .double 6.0
