/* cg(long nx, long ny, long nz, long iters, const double *b, double *x,
 *    double *work)
 *
 * Runs `iters` iterations of the unpreconditioned conjugate gradient method
 * for the 3D 7-point Laplacian on an nx*ny*nz grid.  Point (i,j,k) is held
 * at element (i*ny + j)*nz + k.  x holds the initial guess on entry and the
 * final iterate on exit.  work[0..3n) (n = nx*ny*nz) is scratch, used as
 *   r  = work[0 .. n)    p = work[n .. 2n)    Ap = work[2n .. 3n).
 * Returns r.r of the final residual (the initial residual if iters == 0).
 *
 * A applied to u at a grid point: 6*u minus u at each existing neighbour
 * (one step in i, j or k in either direction); outside neighbours are 0.
 *
 * GNU assembler, AT&T syntax, x86-64 System V, AVX/AVX2 only (no AVX-512),
 * no external calls.  Helpers preserve every register (except rax/rcx/rdx
 * and xmm0-xmm3) that the CG driver keeps live.
 */

    .text
    .globl cg
    .type  cg, @function
    .p2align 4
cg:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp                     /* keep %rsp 16-byte aligned */

    /* Driver's live registers:
     *   r12 = n   r13 = nz   r14 = si = ny*nz   r15 = iters
     *   rbx = x   rbp = b    r10 = work
     *   xmm4 = rr  xmm5 = alpha  xmm7 = beta   (xmm6 scratch)          */
    mov  %rdx, %r13                   /* nz */
    mov  %rsi, %r14
    imul %rdx, %r14                   /* si = ny*nz */
    imul %rsi, %rdi
    imul %rdx, %rdi                   /* n = nx*ny*nz */
    mov  %rdi, %r12
    mov  %rcx, %r15                   /* iters */
    mov  %r8,  %rbp                   /* b */
    mov  %r9,  %rbx                   /* x */
    mov  64(%rsp), %r10               /* work (7th argument) */

    /* ---------------- r = b - A*x -------------------------------------- */
    mov  %r12, %rax
    shl  $3, %rax                     /* 8n bytes */
    lea  (%r10,%rax,2), %rdi          /* Ap = work + 2n */
    mov  %rbx, %rsi                   /* src = x */
    call .Lmv                         /* Ap = A*x; %rdi preserved */

    mov  %r12, %rax
    shl  $3, %rax
    mov  %rax, %r9                    /* 8n byte count */
    mov  %r9, %r8
    and  $-32, %r8                    /* end of vector part */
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

    /* ---------------- rr = r.r ----------------------------------------- */
    mov  %r10, %rdi
    mov  %r10, %rsi
    mov  %r12, %rdx
    call .Ldot
    vmovapd %xmm0, %xmm4              /* rr */

    /* ---------------- p = r -------------------------------------------- */
    mov  %r12, %rax
    shl  $3, %rax
    mov  %rax, %r9
    mov  %r9, %r8
    and  $-32, %r8
    lea  (%r10,%rax), %rdi            /* p = work + n */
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
    lea  (%r10,%rax), %rsi            /* p */
    mov  %r12, %rdx
    mov  %rbx, %rdi
    vmovapd %xmm5, %xmm0
    call .Laxpy

    /* r -= alpha * Ap */
    mov  %r12, %rax
    shl  $3, %rax
    lea  (%r10,%rax,2), %rsi          /* Ap */
    mov  %r12, %rdx
    mov  %r10, %rdi                   /* r */
    vpxor  %xmm6, %xmm6, %xmm6
    vsubsd %xmm5, %xmm6, %xmm6        /* -alpha */
    vmovapd %xmm6, %xmm0
    call .Laxpy

    /* rr_new = r.r ;  beta = rr_new / rr */
    mov  %r10, %rdi
    mov  %r10, %rsi
    mov  %r12, %rdx
    call .Ldot
    vdivsd %xmm4, %xmm0, %xmm7        /* beta */
    vmovapd %xmm0, %xmm4              /* rr = rr_new */

    /* p = r + beta * p */
    mov  %r12, %rax
    shl  $3, %rax
    lea  (%r10,%rax), %rdi            /* p */
    mov  %r10, %rsi                   /* r */
    mov  %r12, %rdx
    vmovapd %xmm7, %xmm0
    call .Laxpby

    sub  $1, %r15
    jnz  .Lcg_iter

.Lcg_done:
    vmovapd %xmm4, %xmm0
    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret
.size cg, .-cg

/* ---------------------------------------------------------------------------
 * .Lmv:  (%rdi)[e] = A * (%rsi)[e]  for all n grid points.
 *
 * Straight nested loops (i, then j, then k innermost).  All offsets are
 * byte offsets of double elements.  Per i-block of ny*nz elements:
 *   r9  = block base, r12 = block end (= r9 + 8*si).
 * Per j-row of nz elements: r10 = row base, r13 = column end (= r10 + 8*nz),
 * rbp = column end - 8.  r11 walks the column; per element:
 *   dst[off] = 6*src[off]
 *     - src[off-8*si] if r9 != 0          (i-1 neighbour)
 *     - src[off+8*si] if r12 != 8n        (i+1 neighbour)
 *     - src[off-8*nz] if r10 != r9        (j-1 neighbour)
 *     - src[off+8*nz] if r13 != r12       (j+1 neighbour)
 *     - src[off-8]    if r11 != r10       (k-1 neighbour)
 *     - src[off+8]    if r11 < rbp        (k+1 neighbour)
 * Clobbers rax, rcx, rdx (caller-saved); uses r8-r11, rbp, r12-r14 only
 * after saving them.  %rdi and %rsi are not modified.  Uses xmm0, xmm1.
 * ------------------------------------------------------------------------- */
    .p2align 4
.Lmv:
    push %r8
    push %r9
    push %r10
    push %r11
    push %rbp
    push %r12
    push %r13
    push %r14

    mov  %r13, %rcx
    shl  $3, %rcx                     /* rcx = 8*nz  (j stride)  */
    mov  %r14, %rdx
    shl  $3, %rdx                     /* rdx = 8*si  (i stride)  */
    mov  %r12, %r8
    shl  $3, %r8                      /* r8  = 8*n               */
    xor  %r9d, %r9d                   /* r9  = block base (i = 0) */

.Lmv_ib:
    lea  (%r9,%rdx), %r12             /* r12 = block end */
    mov  %r9, %r10                    /* r10 = row base (j = 0) */
.Lmv_row:
    lea  (%r10,%rcx), %r13            /* r13 = column end */
    lea  -8(%r13), %rbp               /* rbp = column end - 8 */
    mov  %r10, %r11                   /* r11 = offset (k = 0) */
.Lmv_k:
    vmovsd (%rsi,%r11), %xmm0
    vaddsd %xmm0, %xmm0, %xmm1        /* 2u */
    vaddsd %xmm1, %xmm0, %xmm0        /* 3u */
    vaddsd %xmm0, %xmm0, %xmm0        /* 6u */

    /* i-1 neighbour */
    test %r9, %r9
    jz   .Lmv_nim
    mov  %r11, %rax
    sub  %rdx, %rax
    vsubsd (%rsi,%rax), %xmm0, %xmm0
.Lmv_nim:
    /* i+1 neighbour */
    cmp  %r8, %r12
    je   .Lmv_nip
    mov  %r11, %rax
    add  %rdx, %rax
    vsubsd (%rsi,%rax), %xmm0, %xmm0
.Lmv_nip:
    /* j-1 neighbour */
    cmp  %r9, %r10
    je   .Lmv_njm
    mov  %r11, %rax
    sub  %rcx, %rax
    vsubsd (%rsi,%rax), %xmm0, %xmm0
.Lmv_njm:
    /* j+1 neighbour */
    cmp  %r12, %r13
    je   .Lmv_njp
    mov  %r11, %rax
    add  %rcx, %rax
    vsubsd (%rsi,%rax), %xmm0, %xmm0
.Lmv_njp:
    /* k-1 neighbour */
    cmp  %r10, %r11
    je   .Lmv_nkm
    vsubsd -8(%rsi,%r11), %xmm0, %xmm0
.Lmv_nkm:
    /* k+1 neighbour */
    cmp  %rbp, %r11
    jge  .Lmv_nkp
    vsubsd 8(%rsi,%r11), %xmm0, %xmm0
.Lmv_nkp:
    vmovsd %xmm0, (%rdi,%r11)

    add  $8, %r11
    cmp  %r13, %r11
    jne  .Lmv_k                       /* whole column done? */
    add  %rcx, %r10
    cmp  %r12, %r10
    jne  .Lmv_row                     /* whole i-block done? */
    mov  %r12, %r9
    cmp  %r8, %r9
    jne  .Lmv_ib                      /* whole array done? */

    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %r11
    pop  %r10
    pop  %r9
    pop  %r8
    ret

/* ---------------------------------------------------------------------------
 * .Ldot:  %xmm0 = sum over i < %rdx of (%rdi)[i] * (%rsi)[i]
 * Preserves rdi, rsi, rdx and all callee-saved registers; clobbers
 * rax, r8, r9, xmm0-xmm3 / ymm0-yymm3 only.
 * ------------------------------------------------------------------------- */
    .p2align 4
.Ldot:
    push %r8
    push %r9
    mov  %rdx, %r9
    shl  $3, %r9                      /* byte count */
    mov  %r9, %r8
    and  $-32, %r8                    /* end of vector part */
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
    vextractf128 $1, %ymm2, %xmm3     /* xmm3 = [s2, s3] */
    vaddpd  %xmm3, %xmm2, %xmm2       /* xmm2 = [s0+s2, s1+s3] */
    vpermilpd $1, %xmm2, %xmm3        /* xmm3 = [s1+s3, s0+s2] */
    vaddsd  %xmm3, %xmm2, %xmm0       /* total sum */
    pop  %r9
    pop  %r8
    ret

/* ---------------------------------------------------------------------------
 * .Laxpy: (%rdi)[i] += c * (%rsi)[i], i = 0 .. %rdx-1,  c in %xmm0
 * ------------------------------------------------------------------------- */
    .p2align 4
.Laxpy:
    push %r8
    push %r9
    vbroadcastsd %xmm0, %ymm3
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
 * .Laxpby: (%rdi)[i] = (%rsi)[i] + c * (%rdi)[i], i = 0 .. %rdx-1, c in %xmm0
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

    .section .note.GNU-stack,"",@progbits
