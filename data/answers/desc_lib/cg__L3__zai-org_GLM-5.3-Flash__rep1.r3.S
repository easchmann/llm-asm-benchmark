/* cg(long nx, long ny, long nz, long iters, const double *b, double *x,
 *    double *work)
 *
 * Runs `iters` iterations of the unpreconditioned conjugate gradient method
 * for the 3D 7-point Laplacian on an nx*ny*nz grid.  Point (i,j,k) is at
 * index (i*ny + j)*nz + k.  x holds the initial guess on entry and the last
 * iterate on exit.  work[0..3n) (n = nx*ny*nz) is scratch, laid out as
 *   r  = work[0 .. n)      p  = work[n .. 2n)      Ap = work[2n .. 3n).
 * Returns r.r of the final residual.
 *
 * A applied to u: 6*u minus the values at the at most six direct neighbours
 * (i +/- 1, j +/- 1, k +/- 1); neighbours outside the grid count as zero.
 *
 * GNU assembler, AT&T syntax, x86-64 System V.  Uses only AVX/AVX2 (no
 * AVX-512), no external calls.  Every helper preserves all registers that
 * the driver keeps live (rbx, rbp, r10-r15, xmm4-xmm7); it freely uses
 * rax, rcx, rdx, xmm0-xmm3 and restores whatever callee-saved registers
 * it borrowed.
 */

    .text
    .globl cg
    .type  cg, @function
    .p2align 4
cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $24, %rsp                    /* keep 16-byte stack alignment */

    /* Live registers, kept across all helper calls:
     *   r12 = n    r13 = nz    r14 = si = ny*nz
     *   rbx = x    rbp = b     r10 = work   r15 = iters
     *   xmm4 = rr  xmm5 = alpha  xmm7 = beta                          */
    mov  %rdx, %r13
    mov  %rsi, %r14
    imul %rdx, %r14                   /* si = ny*nz */
    imul %rsi, %rdi
    imul %rdx, %rdi                   /* n = nx*ny*nz */
    mov  %rdi, %r12
    mov  %rcx, %r15                   /* iters */
    mov  %r8,  %rbp                   /* b */
    mov  %r9,  %rbx                   /* x */
    mov  80(%rsp), %r10               /* work (first stack argument) */

    /* ---------------- r = b - A*x -------------------------------------- */
    mov  %r12, %rax
    shl  $3, %rax
    lea  (%r10,%rax,2), %rdi          /* Ap = work[2n..3n) */
    mov  %rbx, %rsi
    call .Lmv                         /* Ap = A*x, %rdi preserved */

    mov  %r12, %rax
    shl  $3, %rax                     /* 8n byte count */
    mov  %rax, %r9
    mov  %r9, %r8
    and  $-32, %r8                    /* vector part end */
    xor  %eax, %eax
.Lcg_rb:
    cmp  %r8, %rax
    jge  .Lcg_rs
    vmovupd (%rbp,%rax), %ymm0
    vsubpd  (%rdi,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax)
    add  $32, %rax
    jmp  .Lcg_rb
.Lcg_rs:
    cmp  %r9, %rax
    jge  .Lcg_re
    vmovsd (%rbp,%rax), %xmm0
    vsubsd (%rdi,%rax), %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rax)
    add  $8, %rax
    jmp  .Lcg_rs
.Lcg_re:

    /* ---------------- rr = r.r ;  p = r -------------------------------- */
    mov  %r10, %rdi
    mov  %r10, %rsi
    mov  %r12, %rdx
    call .Ldot
    vmovapd %xmm0, %xmm4              /* rr */

    mov  %r12, %rax
    shl  $3, %rax
    lea  (%r10,%rax), %rdi            /* p = work[n..2n) */
    mov  %rax, %r9
    mov  %r9, %r8
    and  $-32, %r8
    xor  %eax, %eax
.Lcg_pb:
    cmp  %r8, %rax
    jge  .Lcg_ps
    vmovupd (%r10,%rax), %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    add  $32, %rax
    jmp  .Lcg_pb
.Lcg_ps:
    cmp  %r9, %rax
    jge  .Lcg_pe
    vmovsd (%r10,%rax), %xmm0
    vmovsd %xmm0, (%rdi,%rax)
    add  $8, %rax
    jmp  .Lcg_ps
.Lcg_pe:

    test %r15, %r15
    jz   .Lcg_done                    /* iters == 0: return initial r.r */

    .p2align 4
.Lcg_iter:
    /* Ap = A*p */
    mov  %r12, %rax
    shl  $3, %rax
    lea  (%r10,%rax), %rsi            /* p  */
    lea  (%r10,%rax,2), %rdi          /* Ap */
    call .Lmv

    /* alpha = rr / (p.Ap) */
    mov  %r12, %rax
    shl  $3, %rax
    lea  (%r10,%rax), %rdi            /* p  */
    lea  (%r10,%rax,2), %rsi          /* Ap */
    mov  %r12, %rdx
    call .Ldot
    vdivsd %xmm0, %xmm4, %xmm5        /* alpha */

    /* x += alpha * p */
    mov  %r12, %rax
    shl  $3, %rax
    mov  %r12, %rdx
    lea  (%r10,%rax), %rsi
    mov  %rbx, %rdi
    vmovapd %xmm5, %xmm0
    call .Laxpy                       /* x[i] += c * p[i] */

    /* r -= alpha * Ap */
    mov  %r12, %rax
    shl  $3, %rax
    mov  %r12, %rdx
    mov  %r10, %rdi                   /* r  */
    lea  (%r10,%rax,2), %rsi          /* Ap */
    vpxor  %xmm6, %xmm6, %xmm6
    vsubsd %xmm5, %xmm6, %xmm6
    vmovapd %xmm6, %xmm0
    call .Laxpy                       /* r[i] += c * Ap[i] */

    /* rr_new = r.r ; beta = rr_new / rr */
    mov  %r10, %rdi
    mov  %r10, %rsi
    mov  %r12, %rdx
    call .Ldot
    vdivsd %xmm4, %xmm0, %xmm7        /* beta */
    vmovapd %xmm0, %xmm4              /* rr = rr_new */

    /* p = r + beta * p */
    mov  %r12, %rax
    shl  $3, %rax
    mov  %r12, %rdx
    lea  (%r10,%rax), %rdi            /* p */
    mov  %r10, %rsi                   /* r */
    vmovapd %xmm7, %xmm0
    call .Laxpby                      /* p[i] = r[i] + c * p[i] */

    sub  $1, %r15
    jnz  .Lcg_iter

.Lcg_done:
    vmovapd %xmm4, %xmm0
    add  $24, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
.size cg, .-cg

/* ---------------------------------------------------------------------------
 * .Lmv:  (%rdi) = A * (%rsi)  over n grid points (byte offsets follow).
 * Steps (each a set of elementwise "dst[off] -= src[off + s]" passes):
 *   1. dst = 6 * src (all points)
 *   2. j-neighbours, per i-block (block = ny*nz points = [bb, bb+8si)):
 *        dst[bb+8nz .. bb+8si)      -= src[. - 8nz]           (j-1)
 *        dst[bb .. bb+8si-8nz)      -= src[. + 8nz]           (j+1)
 *   3. i-neighbours (whole array):
 *        dst[8si .. 8n)             -= src[. - 8si]           (i-1)
 *        dst[0 .. 8n-8si)           -= src[. + 8si]           (i+1)
 *   4. k-neighbours, row = nz consecutive points (stride 8nz):
 *        dst[row+0]      -= src[row+1]                        (nz >= 2)
 *        dst[off]        -= src[off-8] and src[off+8] for off in
 *                           [row+8, row+8nz-8)
 *        dst[row+8nz-8]  -= src[row+8nz-16]                   (nz >= 2)
 * Vector loops run over [start, start + (len & -32)), scalar over the rest.
 * Reads r12(n), r13(nz), r14(si).  Preserves rdi, rsi and all callee-saved.
 * ------------------------------------------------------------------------- */
    .p2align 4
.Lmv:
    push %r8
    push %r9
    push %r10
    push %r11
    push %rbp
    mov  %r13, %rcx
    shl  $3, %rcx                     /* rcx = 8nz */
    mov  %r14, %rdx
    shl  $3, %rdx                     /* rdx = 8si */
    mov  %r12, %r8
    shl  $3, %r8                      /* r8  = 8n  */

    /* ---- 1. dst = 6 * src ---- */
    mov  %r8, %r9
    and  $-32, %r9
    xor  %eax, %eax
.Lmv_Av:
    cmp  %r9, %rax
    jge  .Lmv_Ast
    vmovupd (%rsi,%rax), %ymm0
    vmulpd  .LC6(%rip), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    add  $32, %rax
    jmp  .Lmv_Av
.Lmv_Ast:
    cmp  %r8, %rax
    jge  .Lmv_Adone
    vmovsd (%rsi,%rax), %xmm0
    vmulsd .LC6(%rip), %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%rax)
    add  $8, %rax
    jmp  .Lmv_Ast
.Lmv_Adone:

    /* ---- 2a. j-1:  dst[bb+8nz .. bb+8si) -= src[. - 8nz] ---- */
    mov  %rsi, %rbp
    sub  %rcx, %rbp                   /* rbp = src - 8nz */
    xor  %r11d, %r11d                 /* block base */
.Lmv_B1b:
    cmp  %r8, %r11
    jge  .Lmv_B1e
    lea  (%r11,%rcx), %rax            /* start */
    lea  (%r11,%rdx), %r10            /* end   */
    mov  %r10, %r9
    sub  %rax, %r9
    and  $-32, %r9
    add  %rax, %r9                    /* vector end */
.Lmv_B1v:
    cmp  %r9, %rax
    jge  .Lmv_B1t
    vmovupd (%rdi,%rax), %ymm1
    vsubpd  (%rbp,%rax), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax)
    add  $32, %rax
    jmp  .Lmv_B1v
.Lmv_B1t:
    cmp  %r10, %rax
    jge  .Lmv_B1n
    vmovsd (%rdi,%rax), %xmm1
    vsubsd (%rbp,%rax), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax)
    add  $8, %rax
    jmp  .Lmv_B1t
.Lmv_B1n:
    add  %rdx, %r11
    jmp  .Lmv_B1b
.Lmv_B1e:

    /* ---- 2b. j+1:  dst[bb .. bb+8si-8nz) -= src[. + 8nz] ---- */
    mov  %rsi, %rbp
    add  %rcx, %rbp                   /* rbp = src + 8nz */
    xor  %r11d, %r11d
.Lmv_B2b:
    cmp  %r8, %r11
    jge  .Lmv_B2e
    mov  %r11, %rax                   /* start = bb */
    lea  (%r11,%rdx), %r10
    sub  %rcx, %r10                   /* end */
    mov  %r10, %r9
    sub  %rax, %r9
    and  $-32, %r9
    add  %rax, %r9
.Lmv_B2v:
    cmp  %r9, %rax
    jge  .Lmv_B2t
    vmovupd (%rdi,%rax), %ymm1
    vsubpd  (%rbp,%rax), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax)
    add  $32, %rax
    jmp  .Lmv_B2v
.Lmv_B2t:
    cmp  %r10, %rax
    jge  .Lmv_B2n
    vmovsd (%rdi,%rax), %xmm1
    vsubsd (%rbp,%rax), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax)
    add  $8, %rax
    jmp  .Lmv_B2t
.Lmv_B2n:
    add  %rdx, %r11
    jmp  .Lmv_B2b
.Lmv_B2e:

    /* ---- 3a. i-1:  dst[8si .. 8n) -= src[. - 8si] ---- */
    mov  %rsi, %rbp
    sub  %rdx, %rbp                   /* rbp = src - 8si */
    mov  %rdx, %rax                   /* start */
    mov  %r8, %r10                    /* end */
    mov  %r10, %r9
    sub  %rax, %r9
    and  $-32, %r9
    add  %rax, %r9
.Lmv_C1v:
    cmp  %r9, %rax
    jge  .Lmv_C1t
    vmovupd (%rdi,%rax), %ymm1
    vsubpd  (%rbp,%rax), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax)
    add  $32, %rax
    jmp  .Lmv_C1v
.Lmv_C1t:
    cmp  %r10, %rax
    jge  .Lmv_C2b
    vmovsd (%rdi,%rax), %xmm1
    vsubsd (%rbp,%rax), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax)
    add  $8, %rax
    jmp  .Lmv_C1t

    /* ---- 3b. i+1:  dst[0 .. 8n-8si) -= src[. + 8si] ---- */
.Lmv_C2b:
    mov  %rsi, %rbp
    add  %rdx, %rbp                   /* rbp = src + 8si */
    xor  %eax, %eax                   /* start = 0 */
    mov  %r8, %r10
    sub  %rdx, %r10                   /* end */
    mov  %r10, %r9
    and  $-32, %r9                    /* vector end */
.Lmv_C2v:
    cmp  %r9, %rax
    jge  .Lmv_C2t
    vmovupd (%rdi,%rax), %ymm1
    vsubpd  (%rbp,%rax), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax)
    add  $32, %rax
    jmp  .Lmv_C2v
.Lmv_C2t:
    cmp  %r10, %rax
    jge  .Lmv_Db
    vmovsd (%rdi,%rax), %xmm1
    vsubsd (%rbp,%rax), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax)
    add  $8, %rax
    jmp  .Lmv_C2t

    /* ---- 4. k-neighbours, per row ---- */
.Lmv_Db:
    xor  %r11d, %r11d                 /* byte offset of current row */
.Lmv_Dr:
    cmp  $2, %r13
    jl   .Lmv_Dm
    /* first element of the row (k = 0): only k+1 neighbour */
    vmovsd (%rdi,%r11), %xmm1
    vsubsd 8(%rsi,%r11), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%r11)
.Lmv_Dm:
    /* middle k = 1..nz-2: pass A (k-1 neighbour) */
    mov  %rsi, %rbp
    sub  $8, %rbp                     /* rbp = src - 8 */
    lea  8(%r11), %rax                /* start */
    lea  (%r11,%rcx), %r10
    sub  $8, %r10                     /* end = row + 8nz - 8 */
    mov  %r10, %r9
    sub  %rax, %r9
    and  $-32, %r9
    add  %rax, %r9
.Lmv_D1v:
    cmp  %r9, %rax
    jge  .Lmv_D1t
    vmovupd (%rdi,%rax), %ymm1
    vsubpd  (%rbp,%rax), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax)
    add  $32, %rax
    jmp  .Lmv_D1v
.Lmv_D1t:
    cmp  %r10, %rax
    jge  .Lmv_D2b
    vmovsd (%rdi,%rax), %xmm1
    vsubsd (%rbp,%rax), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax)
    add  $8, %rax
    jmp  .Lmv_D1t

    /* pass B: k+1 neighbour on the same range */
.Lmv_D2b:
    mov  %rsi, %rbp
    add  $8, %rbp                     /* rbp = src + 8 */
    lea  8(%r11), %rax
    lea  (%r11,%rcx), %r10
    sub  $8, %r10
    mov  %r10, %r9
    sub  %rax, %r9
    and  $-32, %r9
    add  %rax, %r9
.Lmv_D2v:
    cmp  %r9, %rax
    jge  .Lmv_D2t
    vmovupd (%rdi,%rax), %ymm1
    vsubpd  (%rbp,%rax), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax)
    add  $32, %rax
    jmp  .Lmv_D2v
.Lmv_D2t:
    cmp  %r10, %rax
    jge  .Lmv_D3
    vmovsd (%rdi,%rax), %xmm1
    vsubsd (%rbp,%rax), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax)
    add  $8, %rax
    jmp  .Lmv_D2t

.Lmv_D3:
    cmp  $2, %r13
    jl   .Lmv_Dadv
    /* last element of the row (k = nz-1): only k-1 neighbour */
    lea  (%r11,%rcx), %rax
    sub  $8, %rax                     /* dst offset = row + 8nz - 8 */
    vmovsd (%rdi,%rax), %xmm1
    vsubsd -8(%rsi,%rax), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax)
.Lmv_Dadv:
    add  %rcx, %r11                   /* next row */
    cmp  %r8, %r11                    /* r11 < 8n ? */
    jl   .Lmv_Dr
.Lmv_de:
    pop  %rbp
    pop  %r11
    pop  %r10
    pop  %r9
    pop  %r8
    ret

/* ---------------------------------------------------------------------------
 * .Ldot:  %xmm0 = sum (%rdi)[i] * (%rsi)[i], i = 0 .. %rdx-1
 * Preserves rdi, rsi, rdx and all callee-saved registers.
 * ------------------------------------------------------------------------- */
    .p2align 4
.Ldot:
    push %r8
    push %r9
    mov  %rdx, %r9
    shl  $3, %r9                      /* 8n bytes */
    mov  %r9, %r8
    and  $-32, %r8                    /* vector part */
    vxorpd %ymm2, %ymm2, %ymm2
    xor  %eax, %eax
.Ldt_v:
    cmp  %r8, %rax
    jge  .Ldt_s
    vmovupd (%rdi,%rax), %ymm0
    vmulpd  (%rsi,%rax), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    add  $32, %rax
    jmp  .Ldt_v
.Ldt_s:
    cmp  %r9, %rax
    jge  .Ldt_h
    vmovsd (%rdi,%rax), %xmm0
    vmulsd (%rsi,%rax), %xmm0, %xmm0
    vaddsd %xmm0, %xmm2, %xmm2
    add  $8, %rax
    jmp  .Ldt_s
.Ldt_h:
    vextractf128 $1, %ymm2, %xmm3     /* xmm3 = [c, d] */
    vaddpd  %xmm3, %xmm2, %xmm2       /* xmm2 = [a+c, b+d] */
    vhaddpd %xmm2, %xmm2, %xmm0       /* both lanes = a+b+c+d */
    pop  %r9
    pop  %r8
    ret

/* ---------------------------------------------------------------------------
 * .Laxpy: (dst[i] += c * src[i], i = 0 .. n-1)
 *         %rdi = dst, %rsi = src, %xmm0 = c, %rdx = n
 * ------------------------------------------------------------------------- */
    .p2align 4
.Laxpy:
    push %r8
    push %r9
    vbroadcastsd %xmm0, %ymm3         /* ymm3 = [c,c,c,c] */
    mov  %rdx, %r9
    shl  $3, %r9
    mov  %r9, %r8
    and  $-32, %r8
    xor  %eax, %eax
.Lax_v:
    cmp  %r8, %rax
    jge  .Lax_s
    vmovupd (%rsi,%rax), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  (%rdi,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    add  $32, %rax
    jmp  .Lax_v
.Lax_s:
    cmp  %r9, %rax
    jge  .Lax_d
    vmovsd (%rsi,%rax), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vaddsd (%rdi,%rax), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax)
    add  $8, %rax
    jmp  .Lax_s
.Lax_d:
    pop  %r9
    pop  %r8
    ret

/* ---------------------------------------------------------------------------
 * .Laxpby: dst[i] = src[i] + c * dst[i], i = 0 .. n-1
 *          %rdi = dst, %rsi = src, %xmm0 = c, %rdx = n
 * ------------------------------------------------------------------------- */
    .p2align 4
.Laxpby:
    push %r8
    push %r9
    vbroadcastsd %xmm0, %ymm3
    mov  %rdx, %r9
    shl  $3, %r9
    mov  %r9, %r8
    and  $-32, %r8
    xor  %eax, %eax
.Lxb_v:
    cmp  %r8, %rax
    jge  .Lxb_s
    vmovupd (%rdi,%rax), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  (%rsi,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    add  $32, %rax
    jmp  .Lxb_v
.Lxb_s:
    cmp  %r9, %rax
    jge  .Lxb_d
    vmovsd (%rdi,%rax), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vaddsd (%rsi,%rax), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax)
    add  $8, %rax
    jmp  .Lxb_s
.Lxb_d:
    pop  %r9
    pop  %r8
    ret

    .section .rodata
    .balign 32
.LC6:
    .double 6.0, 6.0, 6.0, 6.0

    .section .note.GNU-stack,"",@progbits
