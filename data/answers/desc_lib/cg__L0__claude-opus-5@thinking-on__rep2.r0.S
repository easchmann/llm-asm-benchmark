/* cg: conjugate-gradient solver for the 7-point Laplacian
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work)
 *
 * x86-64 System V, GNU as (AT&T syntax), SSE2/AVX/AVX2 only.
 *
 * Reduction loops (dot products) are evaluated strictly in the
 * reference order so the result is bit-identical; element-wise
 * loops are vectorised (which does not change any rounding).
 */

        .text
        .globl  cg
        .type   cg, @function

/* ------------------------------------------------------------------ */
/* cg frame layout (relative to %rsp after prologue):                  */
/*    0 : b                                                            */
/*    8 : p                                                            */
/*   16 : q                                                            */
/*   24 : iters                                                        */
/*   32 : rr                                                           */
/*   40 : scalar (alpha / beta)                                        */
/*   48 : iteration counter                                            */
/* persistent: %r12=nx %r13=ny %r14=nz %r15=n %rbx=x %rbp=r            */
/* ------------------------------------------------------------------ */
cg:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $72, %rsp

        mov     %rdi, %r12                  /* nx    */
        mov     %rsi, %r13                  /* ny    */
        mov     %rdx, %r14                  /* nz    */
        mov     %rcx, 24(%rsp)              /* iters */
        mov     %r8,  0(%rsp)               /* b     */
        mov     %r9,  %rbx                  /* x     */
        mov     128(%rsp), %rbp             /* work -> r */

        mov     %r12, %r15
        imul    %r13, %r15
        imul    %r14, %r15                  /* n = nx*ny*nz */

        lea     (%rbp,%r15,8), %rax
        mov     %rax, 8(%rsp)               /* p = work + n   */
        lea     (%rax,%r15,8), %rax
        mov     %rax, 16(%rsp)              /* q = work + 2n  */

        /* apply(nx,ny,nz,x,q) */
        mov     %rbx, %rdi
        mov     16(%rsp), %rsi
        call    .Lapply

        /* r[i] = b[i]-q[i]; p[i] = r[i] */
        mov     0(%rsp),  %rdi              /* b */
        mov     16(%rsp), %rsi              /* q */
        mov     8(%rsp),  %rcx              /* p */
        mov     %rbp, %rdx                  /* r */
        mov     %r15, %r8
.Linit4:
        cmp     $4, %r8
        jl      .Linit1
        vmovupd (%rdi), %ymm0
        vsubpd  (%rsi), %ymm0, %ymm0
        vmovupd %ymm0, (%rdx)
        vmovupd %ymm0, (%rcx)
        add     $32, %rdi
        add     $32, %rsi
        add     $32, %rcx
        add     $32, %rdx
        sub     $4,  %r8
        jmp     .Linit4
.Linit1:
        test    %r8, %r8
        jle     .Linit_done
        vmovsd  (%rdi), %xmm0
        vsubsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx)
        vmovsd  %xmm0, (%rcx)
        add     $8, %rdi
        add     $8, %rsi
        add     $8, %rcx
        add     $8, %rdx
        dec     %r8
        jmp     .Linit1
.Linit_done:

        /* rr = dot(n,r,r) */
        mov     %rbp, %rdi
        mov     %rbp, %rsi
        mov     %r15, %rdx
        call    .Ldot
        vmovsd  %xmm0, 32(%rsp)

        movq    $0, 48(%rsp)
.Lit:
        mov     48(%rsp), %rax
        cmp     24(%rsp), %rax
        jge     .Lit_end

        /* apply(nx,ny,nz,p,q) */
        mov     8(%rsp),  %rdi
        mov     16(%rsp), %rsi
        call    .Lapply

        /* alpha = rr / dot(n,p,q) */
        mov     8(%rsp),  %rdi
        mov     16(%rsp), %rsi
        mov     %r15, %rdx
        call    .Ldot
        vmovsd  32(%rsp), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm0
        vmovsd  %xmm0, 40(%rsp)
        vbroadcastsd 40(%rsp), %ymm3        /* alpha */

        /* x += alpha*p ; r -= alpha*q */
        mov     %rbx, %rdi                  /* x */
        mov     %rbp, %rsi                  /* r */
        mov     8(%rsp),  %rcx              /* p */
        mov     16(%rsp), %rdx              /* q */
        mov     %r15, %r8
.Lax4:
        cmp     $4, %r8
        jl      .Lax1
        vmulpd  (%rcx), %ymm3, %ymm0
        vaddpd  (%rdi), %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        vmulpd  (%rdx), %ymm3, %ymm1
        vmovupd (%rsi), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rsi)
        add     $32, %rdi
        add     $32, %rsi
        add     $32, %rcx
        add     $32, %rdx
        sub     $4,  %r8
        jmp     .Lax4
.Lax1:
        test    %r8, %r8
        jle     .Lax_done
        vmulsd  (%rcx), %xmm3, %xmm0
        vaddsd  (%rdi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        vmulsd  (%rdx), %xmm3, %xmm1
        vmovsd  (%rsi), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rsi)
        add     $8, %rdi
        add     $8, %rsi
        add     $8, %rcx
        add     $8, %rdx
        dec     %r8
        jmp     .Lax1
.Lax_done:

        /* rr_new = dot(n,r,r) ; beta = rr_new/rr ; rr = rr_new */
        mov     %rbp, %rdi
        mov     %rbp, %rsi
        mov     %r15, %rdx
        call    .Ldot
        vmovsd  32(%rsp), %xmm1             /* old rr */
        vmovsd  %xmm0, 32(%rsp)             /* rr = rr_new */
        vdivsd  %xmm1, %xmm0, %xmm0         /* beta */
        vmovsd  %xmm0, 40(%rsp)
        vbroadcastsd 40(%rsp), %ymm3

        /* p = r + beta*p */
        mov     %rbp, %rsi                  /* r */
        mov     8(%rsp), %rcx               /* p */
        mov     %r15, %r8
.Lpb4:
        cmp     $4, %r8
        jl      .Lpb1
        vmulpd  (%rcx), %ymm3, %ymm0
        vaddpd  (%rsi), %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)
        add     $32, %rsi
        add     $32, %rcx
        sub     $4,  %r8
        jmp     .Lpb4
.Lpb1:
        test    %r8, %r8
        jle     .Lpb_done
        vmulsd  (%rcx), %xmm3, %xmm0
        vaddsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)
        add     $8, %rsi
        add     $8, %rcx
        dec     %r8
        jmp     .Lpb1
.Lpb_done:

        incq    48(%rsp)
        jmp     .Lit

.Lit_end:
        vmovsd  32(%rsp), %xmm0
        add     $72, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        vzeroupper
        ret
        .size   cg, .-cg

/* ------------------------------------------------------------------ */
/* .Ldot : %rdi = a, %rsi = b, %rdx = n  ->  %xmm0                     */
/* strictly sequential accumulation (bit-exact with the reference)     */
/* ------------------------------------------------------------------ */
.Ldot:
        vxorpd  %xmm0, %xmm0, %xmm0
        mov     %rdx, %rcx
        xor     %eax, %eax
.Ldot4:
        cmp     $4, %rcx
        jl      .Ldot1
        vmovsd    (%rdi,%rax,8), %xmm1
        vmulsd    (%rsi,%rax,8), %xmm1, %xmm1
        vmovsd   8(%rdi,%rax,8), %xmm2
        vmulsd   8(%rsi,%rax,8), %xmm2, %xmm2
        vmovsd  16(%rdi,%rax,8), %xmm3
        vmulsd  16(%rsi,%rax,8), %xmm3, %xmm3
        vmovsd  24(%rdi,%rax,8), %xmm4
        vmulsd  24(%rsi,%rax,8), %xmm4, %xmm4
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm2, %xmm0, %xmm0
        vaddsd  %xmm3, %xmm0, %xmm0
        vaddsd  %xmm4, %xmm0, %xmm0
        add     $4, %rax
        sub     $4, %rcx
        jmp     .Ldot4
.Ldot1:
        test    %rcx, %rcx
        jle     .Ldot_end
        vmovsd  (%rdi,%rax,8), %xmm1
        vmulsd  (%rsi,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        inc     %rax
        dec     %rcx
        jmp     .Ldot1
.Ldot_end:
        ret

/* ------------------------------------------------------------------ */
/* .Lapply : %rdi = u, %rsi = v, uses %r12=nx %r13=ny %r14=nz          */
/*                                                                     */
/* For every row (i,j) the value is built in the reference order:      */
/*   s = 6*u[c]                                                        */
/*   s -= u[c-ny*nz]  (i>0)                                            */
/*   s -= u[c+ny*nz]  (i<nx-1)                                         */
/*   s -= u[c-nz]     (j>0)                                            */
/*   s -= u[c+nz]     (j<ny-1)                                         */
/*   s -= u[c-1]      (k>0)                                            */
/*   s -= u[c+1]      (k<nz-1)                                         */
/* The first five steps are done in one pass over the row (the four    */
/* i/j offsets are collected in a small stack list), the k-neighbours  */
/* afterwards, so the per-element operation order is preserved.        */
/*                                                                     */
/* apply frame: 0..24 offset list, 32 = i, 40 = j, 48 = list end       */
/* ------------------------------------------------------------------ */
.Lapply:
        push    %rbx
        push    %rbp
        sub     $64, %rsp

        vbroadcastsd .Lsix(%rip), %ymm15

        mov     %r13, %r11
        imul    %r14, %r11
        shl     $3,   %r11                  /* ny*nz*8 */
        mov     %r14, %r10
        shl     $3,   %r10                  /* nz*8    */

        xor     %ebx, %ebx                  /* byte offset of row start */
        movq    $0, 32(%rsp)                /* i = 0 */
.Lap_i:
        mov     32(%rsp), %rax
        cmp     %r12, %rax
        jge     .Lap_iend
        movq    $0, 40(%rsp)                /* j = 0 */
.Lap_j:
        mov     40(%rsp), %rcx
        cmp     %r13, %rcx
        jge     .Lap_jend

        /* ---- build neighbour offset list for this row ---- */
        mov     %rsp, %rax
        mov     32(%rsp), %rdx              /* i */
        test    %rdx, %rdx
        jle     .Lap_o1
        mov     %r11, %rbp
        neg     %rbp
        mov     %rbp, (%rax)
        add     $8, %rax
.Lap_o1:
        lea     -1(%r12), %rbp
        cmp     %rbp, %rdx
        jge     .Lap_o2
        mov     %r11, (%rax)
        add     $8, %rax
.Lap_o2:
        mov     40(%rsp), %rdx              /* j */
        test    %rdx, %rdx
        jle     .Lap_o3
        mov     %r10, %rbp
        neg     %rbp
        mov     %rbp, (%rax)
        add     $8, %rax
.Lap_o3:
        lea     -1(%r13), %rbp
        cmp     %rbp, %rdx
        jge     .Lap_o4
        mov     %r10, (%rax)
        add     $8, %rax
.Lap_o4:
        mov     %rax, 48(%rsp)              /* end of list */

        lea     (%rdi,%rbx), %r8            /* &u[row] */
        lea     (%rsi,%rbx), %r9            /* &v[row] */
        mov     %r14, %rdx                  /* count = nz */

        sub     %rsp, %rax                  /* 8 * number of offsets */
        cmp     $32, %rax
        je      .Lap_full

        /* ---- generic path (row on a boundary) ---- */
.Lap_g4:
        cmp     $4, %rdx
        jl      .Lap_g1
        vmulpd  (%r8), %ymm15, %ymm0
        mov     %rsp, %rax
        mov     48(%rsp), %rcx
.Lap_g4o:
        cmp     %rcx, %rax
        je      .Lap_g4s
        mov     (%rax), %rbp
        vsubpd  (%r8,%rbp), %ymm0, %ymm0
        add     $8, %rax
        jmp     .Lap_g4o
.Lap_g4s:
        vmovupd %ymm0, (%r9)
        add     $32, %r8
        add     $32, %r9
        sub     $4,  %rdx
        jmp     .Lap_g4
.Lap_g1:
        test    %rdx, %rdx
        jle     .Lap_phaseB
        vmulsd  (%r8), %xmm15, %xmm0
        mov     %rsp, %rax
        mov     48(%rsp), %rcx
.Lap_g1o:
        cmp     %rcx, %rax
        je      .Lap_g1s
        mov     (%rax), %rbp
        vsubsd  (%r8,%rbp), %xmm0, %xmm0
        add     $8, %rax
        jmp     .Lap_g1o
.Lap_g1s:
        vmovsd  %xmm0, (%r9)
        add     $8, %r8
        add     $8, %r9
        dec     %rdx
        jmp     .Lap_g1

        /* ---- interior row: all four i/j neighbours present ---- */
.Lap_full:
        mov     %r11, %rcx
        neg     %rcx                        /* -ny*nz*8 */
        mov     %r10, %rax
        neg     %rax                        /* -nz*8    */
.Lap_f4:
        cmp     $4, %rdx
        jl      .Lap_f1
        vmulpd  (%r8), %ymm15, %ymm0
        vsubpd  (%r8,%rcx), %ymm0, %ymm0
        vsubpd  (%r8,%r11), %ymm0, %ymm0
        vsubpd  (%r8,%rax), %ymm0, %ymm0
        vsubpd  (%r8,%r10), %ymm0, %ymm0
        vmovupd %ymm0, (%r9)
        add     $32, %r8
        add     $32, %r9
        sub     $4,  %rdx
        jmp     .Lap_f4
.Lap_f1:
        test    %rdx, %rdx
        jle     .Lap_phaseB
        vmulsd  (%r8), %xmm15, %xmm0
        vsubsd  (%r8,%rcx), %xmm0, %xmm0
        vsubsd  (%r8,%r11), %xmm0, %xmm0
        vsubsd  (%r8,%rax), %xmm0, %xmm0
        vsubsd  (%r8,%r10), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        add     $8, %r8
        add     $8, %r9
        dec     %rdx
        jmp     .Lap_f1

        /* ---- k-direction neighbours (all inside this row) ---- */
.Lap_phaseB:
        cmp     $1, %r14
        jle     .Lap_rowend
        lea     (%rdi,%rbx), %r8
        lea     (%rsi,%rbx), %r9
        /* k = 0 : only right neighbour */
        vmovsd  (%r9), %xmm0
        vsubsd  8(%r8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        /* k = nz-1 : only left neighbour */
        vmovsd  -8(%r9,%r10), %xmm0
        vsubsd  -16(%r8,%r10), %xmm0, %xmm0
        vmovsd  %xmm0, -8(%r9,%r10)
        /* 1 <= k <= nz-2 : both neighbours */
        mov     %r14, %rdx
        sub     $2, %rdx
        jle     .Lap_rowend
        lea     8(%r9), %rcx                /* &v[k], k=1     */
        mov     %r8, %rax                   /* &u[k-1], k=1   */
.Lap_m4:
        cmp     $4, %rdx
        jl      .Lap_m1
        vmovupd (%rcx), %ymm0
        vsubpd  (%rax), %ymm0, %ymm0
        vsubpd  16(%rax), %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)
        add     $32, %rcx
        add     $32, %rax
        sub     $4,  %rdx
        jmp     .Lap_m4
.Lap_m1:
        test    %rdx, %rdx
        jle     .Lap_rowend
        vmovsd  (%rcx), %xmm0
        vsubsd  (%rax), %xmm0, %xmm0
        vsubsd  16(%rax), %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)
        add     $8, %rcx
        add     $8, %rax
        dec     %rdx
        jmp     .Lap_m1

.Lap_rowend:
        add     %r10, %rbx                  /* next row */
        incq    40(%rsp)
        jmp     .Lap_j
.Lap_jend:
        incq    32(%rsp)
        jmp     .Lap_i
.Lap_iend:
        add     $64, %rsp
        pop     %rbp
        pop     %rbx
        ret

        .section .rodata
        .align  8
.Lsix:  .double 6.0

        .section .note.GNU-stack,"",@progbits
