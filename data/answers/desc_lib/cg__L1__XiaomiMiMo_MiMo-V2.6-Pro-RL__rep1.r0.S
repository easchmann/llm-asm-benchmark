/*
 * cg(long nx, long ny, long nz, long iters,
 *    const double *b, double *x, double *work)
 *
 * GNU assembler, AT&T syntax, x86-64 System V ABI, AVX (256 bit) used.
 * No external functions are called.
 *
 * Grid: element (i,j,k) lives at index (i*ny + j)*nz + k
 *   -> k is the contiguous direction, j has stride nz, i has stride ny*nz.
 *
 * work is split into the three vectors r, p, q (each nx*ny*nz doubles).
 */

        .text

/* ------------------------------------------------------------------
 * VEC_SUB:  dst[i] -= src[i]  for %rcx doubles
 *   in  : %rdi = dst, %rsi = src, %rcx = element count
 *   out : %rcx = 0, %rdi/%rsi advanced past the block
 *   clobbers %ymm0/%ymm1
 * ---------------------------------------------------------------- */
        .macro VEC_SUB
.Lvs_loop\@:
        cmp     $4, %rcx
        jl      .Lvs_tail\@
        vmovupd (%rdi), %ymm0
        vmovupd (%rsi), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        add     $32, %rdi
        add     $32, %rsi
        sub     $4, %rcx
        jmp     .Lvs_loop\@
.Lvs_tail\@:
        test    %rcx, %rcx
        jz      .Lvs_done\@
        vmovsd  (%rdi), %xmm0
        vmovsd  (%rsi), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        add     $8, %rdi
        add     $8, %rsi
        dec     %rcx
        jmp     .Lvs_tail\@
.Lvs_done\@:
        .endm

/* ------------------------------------------------------------------
 * LAPL_BASE
 *   k-neighbours only:  d[k] = 6*s[k] - s[k-1] - s[k+1]
 *   in : %r8 = source base, %r9 = destination base
 *   (r8/r9 are preserved, so NEIGH may follow using them)
 * ---------------------------------------------------------------- */
        .macro LAPL_BASE
        mov     %r8, %rsi
        mov     %r9, %rdi
        mov     %r14, %rax
        shl     $3, %rax            /* rax = nz*8 (row length in bytes) */
        mov     %r12, %rcx
        imul    %r13, %rcx          /* rcx = nx*ny (number of rows) */
        cmp     $1, %r14
        je      .Lbas1\@

.Lbasrow\@:
        /* d[0] = 6*s[0] - s[1] */
        vmovsd  (%rsi), %xmm0
        vmulsd  .Lc6(%rip), %xmm0, %xmm0
        vmovsd  8(%rsi), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)

        /* d[nz-1] = 6*s[nz-1] - s[nz-2] */
        vmovsd  -8(%rsi,%rax,1), %xmm0
        vmulsd  .Lc6(%rip), %xmm0, %xmm0
        vmovsd  -16(%rsi,%rax,1), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, -8(%rdi,%rax,1)

        /* interior k = 1 .. nz-2 */
        mov     %r14, %r11
        sub     $2, %r11
        cmp     $4, %r11
        jl      .Lbastail\@

.Lbasvec\@:
        vmovupd (%rsi), %ymm0           /* s[t-1 .. t+2] */
        vmovupd 8(%rsi), %ymm1          /* s[t   .. t+3] */
        vmovupd 16(%rsi), %ymm2         /* s[t+1 .. t+4] */
        vmulpd  %ymm15, %ymm1, %ymm3
        vsubpd  %ymm0, %ymm3, %ymm3
        vsubpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, 8(%rdi)          /* d[t .. t+3] */
        add     $32, %rsi
        add     $32, %rdi
        sub     $4, %r11
        cmp     $4, %r11
        jge     .Lbasvec\@

.Lbastail\@:
        test    %r11, %r11
        jz      .Lbasrowend\@
.Lbasscal\@:
        vmovsd  8(%rsi), %xmm0
        vmulsd  .Lc6(%rip), %xmm0, %xmm0
        vmovsd  (%rsi), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  16(%rsi), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, 8(%rdi)
        add     $8, %rsi
        add     $8, %rdi
        dec     %r11
        jnz     .Lbasscal\@

.Lbasrowend\@:
        add     $16, %rsi
        add     $16, %rdi
        dec     %rcx
        jnz     .Lbasrow\@
        jmp     .Lbasdone\@

        /* special case nz == 1 (no k-neighbours at all) */
.Lbas1\@:
        vmovsd  (%rsi), %xmm0
        vmulsd  .Lc6(%rip), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        add     $8, %rsi
        add     $8, %rdi
        dec     %rcx
        jnz     .Lbas1\@

.Lbasdone\@:
        .endm

/* ------------------------------------------------------------------
 * NEIGH
 *   subtracts the j and i neighbours of every row
 *   in : %r8 = source base, %r9 = destination base
 *   (uses %rax,%rcx,%rdi,%rsi,%r10,%r11 as scratch)
 * ---------------------------------------------------------------- */
        .macro NEIGH
        mov     %r14, %rax
        shl     $3, %rax                /* rax = nz*8 */

        /* j+1 : rows j = 0 .. ny-2  get row j+1 subtracted */
        cmp     $2, %r13
        jl      .Lnj_skip\@
        mov     %r12, %r11
        xor     %r10, %r10
.Lnj2\@:
        lea     (%r9,%r10,1), %rdi
        add     %rax, %rdi
        lea     (%r8,%r10,1), %rsi
        mov     %r13, %rcx
        dec     %rcx
        imul    %r14, %rcx
        VEC_SUB
        add     %r15, %r10
        dec     %r11
        jnz     .Lnj2\@

        /* j-1 : rows j = 1 .. ny-1  get row j-1 subtracted */
        mov     %r12, %r11
        xor     %r10, %r10
.Lnj1\@:
        lea     (%r9,%r10,1), %rdi
        lea     (%r8,%r10,1), %rsi
        add     %rax, %rsi
        mov     %r13, %rcx
        dec     %rcx
        imul    %r14, %rcx
        VEC_SUB
        add     %r15, %r10
        dec     %r11
        jnz     .Lnj1\@

.Lnj_skip\@:

        /* i+1 / i-1 */
        cmp     $2, %r12
        jl      .Lni_skip\@

        /* i+1 : blocks i = 0 .. nx-2 get block i+1 subtracted */
        mov     %r12, %r11
        dec     %r11
        xor     %r10, %r10
.Lni2\@:
        lea     (%r9,%r10,1), %rdi
        lea     (%r8,%r10,1), %rsi
        add     %r15, %rsi
        mov     %r13, %rcx
        imul    %r14, %rcx
        VEC_SUB
        add     %r15, %r10
        dec     %r11
        jnz     .Lni2\@

        /* i-1 : blocks i = 1 .. nx-1 get block i-1 subtracted */
        mov     %r12, %r11
        dec     %r11
        mov     %r15, %r10
.Lni1\@:
        lea     (%r9,%r10,1), %rdi
        lea     (%r8,%r10,1), %rsi
        sub     %r15, %rsi
        mov     %r13, %rcx
        imul    %r14, %rcx
        VEC_SUB
        add     %r15, %r10
        dec     %r11
        jnz     .Lni1\@

.Lni_skip\@:
        .endm

/* ------------------------------------------------------------------
 * DOT
 *   in  : %rdi = a, %rsi = b, %rcx = element count
 *   out : %xmm0 = sum a[i]*b[i]
 *   clobbers %ymm0,%ymm1,%ymm2,%ymm5,%ymm6,%ymm7
 * ---------------------------------------------------------------- */
        .macro DOT
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
.Ldt8\@:
        cmp     $8, %rcx
        jl      .Ldt1\@
        vmovupd (%rdi), %ymm0
        vmovupd (%rsi), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5
        vmovupd 32(%rdi), %ymm0
        vmovupd 32(%rsi), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm2
        vaddpd  %ymm2, %ymm6, %ymm6
        add     $64, %rdi
        add     $64, %rsi
        sub     $8, %rcx
        jmp     .Ldt8\@
.Ldt1\@:
        test    %rcx, %rcx
        jz      .Ldt_red\@
        vmovsd  (%rdi), %xmm0
        vmovsd  (%rsi), %xmm1
        vmulsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm7, %xmm7
        add     $8, %rdi
        add     $8, %rsi
        dec     %rcx
        jmp     .Ldt1\@
.Ldt_red\@:
        vaddpd  %ymm6, %ymm5, %ymm5
        vextractf128 $1, %ymm5, %xmm6
        vaddpd  %xmm6, %xmm5, %xmm5
        vunpckhpd %xmm5, %xmm5, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm0
        vaddsd  %xmm7, %xmm0, %xmm0
        .endm

/* ================================================================== */

        .globl  cg
        .type   cg, @function
        .p2align 4
cg:
        /* rdi=nx  rsi=ny  rdx=nz  rcx=iters  r8=b  r9=x  8(%rsp)=work */
        mov     8(%rsp), %r11           /* work (before we touch the stack) */

        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $80, %rsp

        mov     %rdi, %r12              /* nx */
        mov     %rsi, %r13              /* ny */
        mov     %rdx, %r14              /* nz */
        mov     %rcx, %rbp              /* iters */
        mov     %r8, (%rsp)             /* b */
        mov     %r9, 8(%rsp)            /* x */

        /* stride of the slowest index, S = ny*nz*8 */
        mov     %r13, %r15
        imul    %r14, %r15
        shl     $3, %r15

        /* total byte length of one vector, B = 8*nx*ny*nz */
        mov     %r12, %rax
        imul    %r13, %rax
        imul    %r14, %rax
        lea     (,%rax,8), %rbx

        /* work split: r, p, q */
        mov     %r11, 16(%rsp)          /* r */
        lea     (%r11,%rbx,1), %rax
        mov     %rax, 24(%rsp)          /* p */
        lea     (%r11,%rbx,2), %rax
        mov     %rax, 32(%rsp)          /* q */

        /* constant vector 6.0 */
        vmovupd .Lc6(%rip), %ymm15

        /* r = A(x)  (temporarily) */
        mov     8(%rsp), %r8            /* src = x */
        mov     16(%rsp), %r9           /* dst = r */
        LAPL_BASE
        NEIGH

        /* r = b - r ; p = r */
        mov     (%rsp), %rsi            /* b */
        mov     16(%rsp), %rdi          /* r = A(x) */
        mov     24(%rsp), %rdx          /* p */
        mov     %rbx, %rcx
        shr     $3, %rcx
.Linit_vec:
        cmp     $4, %rcx
        jl      .Linit_scal
        vmovupd (%rsi), %ymm0
        vmovupd (%rdi), %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rdi)
        vmovupd %ymm0, (%rdx)
        add     $32, %rsi
        add     $32, %rdi
        add     $32, %rdx
        sub     $4, %rcx
        jmp     .Linit_vec
.Linit_scal:
        test    %rcx, %rcx
        jz      .Linit_done
        vmovsd  (%rsi), %xmm0
        vmovsd  (%rdi), %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)
        vmovsd  %xmm0, (%rdx)
        add     $8, %rsi
        add     $8, %rdi
        add     $8, %rdx
        dec     %rcx
        jmp     .Linit_scal
.Linit_done:

        /* rr = r . r */
        mov     16(%rsp), %rdi
        mov     %rdi, %rsi
        mov     %rbx, %rcx
        shr     $3, %rcx
        DOT
        vmovsd  %xmm0, 40(%rsp)         /* rr */

        test    %rbp, %rbp
        jz      .Ldone

.Liter:
        /* q = A(p) */
        mov     24(%rsp), %r8
        mov     32(%rsp), %r9
        LAPL_BASE
        NEIGH

        /* pq = p . q */
        mov     24(%rsp), %rdi
        mov     32(%rsp), %rsi
        mov     %rbx, %rcx
        shr     $3, %rcx
        DOT

        /* alpha = rr / pq */
        vmovsd  40(%rsp), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm2
        vmovsd  %xmm2, 48(%rsp)
        vbroadcastsd 48(%rsp), %ymm9

        /* x += alpha*p ; r -= alpha*q ; rr_new = r . r */
        mov     8(%rsp), %r8            /* x */
        mov     24(%rsp), %r9           /* p */
        mov     32(%rsp), %r10          /* q */
        mov     16(%rsp), %r11          /* r */
        mov     %rbx, %rcx
        shr     $3, %rcx
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm7, %ymm7, %ymm7
.Lupd:
        cmp     $4, %rcx
        jl      .Lupd_scal
        vmovupd (%r9), %ymm1            /* p */
        vmulpd  %ymm9, %ymm1, %ymm4     /* alpha*p */
        vmovupd (%r8), %ymm0            /* x */
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd %ymm0, (%r8)
        vmovupd (%r10), %ymm2           /* q */
        vmulpd  %ymm9, %ymm2, %ymm4     /* alpha*q */
        vmovupd (%r11), %ymm3           /* r */
        vsubpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%r11)
        vmulpd  %ymm3, %ymm3, %ymm4
        vaddpd  %ymm4, %ymm5, %ymm5
        add     $32, %r8
        add     $32, %r9
        add     $32, %r10
        add     $32, %r11
        sub     $4, %rcx
        jmp     .Lupd
.Lupd_scal:
        test    %rcx, %rcx
        jz      .Lupd_red
        vmovsd  (%r8), %xmm0
        vmovsd  (%r9), %xmm1
        vmulsd  48(%rsp), %xmm1, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)
        vmovsd  (%r10), %xmm2
        vmulsd  48(%rsp), %xmm2, %xmm4
        vmovsd  (%r11), %xmm3
        vsubsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%r11)
        vmulsd  %xmm3, %xmm3, %xmm4
        vaddsd  %xmm4, %xmm7, %xmm7
        add     $8, %r8
        add     $8, %r9
        add     $8, %r10
        add     $8, %r11
        dec     %rcx
        jmp     .Lupd_scal
.Lupd_red:
        vextractf128 $1, %ymm5, %xmm6
        vaddpd  %xmm6, %xmm5, %xmm5
        vunpckhpd %xmm5, %xmm5, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm0
        vaddsd  %xmm7, %xmm0, %xmm0     /* rr_new */

        /* beta = rr_new / rr ; rr = rr_new */
        vmovsd  40(%rsp), %xmm1
        vdivsd  %xmm1, %xmm0, %xmm2
        vmovsd  %xmm2, 56(%rsp)
        vmovsd  %xmm0, 40(%rsp)

        /* p = r + beta*p */
        vbroadcastsd 56(%rsp), %ymm10
        mov     16(%rsp), %r8           /* r */
        mov     24(%rsp), %r9           /* p */
        mov     %rbx, %rcx
        shr     $3, %rcx
.Lpupd:
        cmp     $4, %rcx
        jl      .Lpupd_scal
        vmovupd (%r8), %ymm0
        vmovupd (%r9), %ymm1
        vmulpd  %ymm10, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r9)
        add     $32, %r8
        add     $32, %r9
        sub     $4, %rcx
        jmp     .Lpupd
.Lpupd_scal:
        test    %rcx, %rcx
        jz      .Lpupd_done
        vmovsd  (%r8), %xmm0
        vmovsd  (%r9), %xmm1
        vmulsd  56(%rsp), %xmm1, %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r9)
        add     $8, %r8
        add     $8, %r9
        dec     %rcx
        jmp     .Lpupd_scal
.Lpupd_done:

        dec     %rbp
        jnz     .Liter

.Ldone:
        vmovsd  40(%rsp), %xmm0         /* return rr */
        vzeroupper
        add     $80, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   cg, .-cg

        .section .rodata
        .align  32
.Lc6:
        .double 6.0, 6.0, 6.0, 6.0

        .section .note.GNU-stack,"",@progbits
