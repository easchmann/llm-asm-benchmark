/* cg( nx, ny, nz, iters, b, x, work ): iters iterations of unpreconditioned
 * conjugate gradient for the 3D 7-point Laplacian on nx x ny x nz grid.
 * Scratch in work: r = work[0..n), p = work[n..2n), Ap = work[2n..3n).
 * GNU as, AT&T syntax, x86-64 System V.  AVX only (no AVX-512).
 * Internal helpers are local labels of this translation unit; no external calls. */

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
    sub  $16, %rsp                /* (%rsp) = iters ; param work at 64(%rsp) */

    /* r12 = n = nx*ny*nz ; r13 = nz ; r14 = si = ny*nz ; rbp = b ; rbx = x ;
     * r10 = work (r, p = work+n, Ap = work+2n) ; xmm4 = rr, xmm5 = alpha,
     * xmm6 = -alpha, xmm7 = beta (all volatile-safe: helpers keep 0..3). */
    mov  %rdx, %r13
    mov  %rsi, %r14
    imul %rdx, %r14
    imul %rsi, %rdi
    imul %rdx, %rdi
    mov  %rdi, %r12
    mov  %rcx, (%rsp)
    mov  %r8,  %rbp
    mov  %r9,  %rbx
    mov  64(%rsp), %r10

    /* Ap = A*x */
    mov  %r12, %rax
    shl  $3, %rax
    lea  (%r10,%rax,2), %rdi
    mov  %rbx, %rsi
    call .Lmv

    /* r = b - Ap   (rdi = Ap base, preserved by .Lmv) */
    mov  %r12, %rcx
    shl  $3, %rcx                 /* rcx = 8n */
    mov  %rcx, %r11
    and  $-32, %r11               /* r11 = vector end */
    mov  %r11, %r8
    sub  $64, %r8                 /* r8 = pair limit */
    xor  %eax, %eax
.Lir_2:
    cmp  %r8, %rax
    jg   .Lir_1
    vmovupd (%rbp,%rax), %ymm0
    vsubpd  (%rdi,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax)
    vmovupd 32(%rbp,%rax), %ymm1
    vsubpd  32(%rdi,%rax), %ymm1, %ymm1
    vmovupd %ymm1, 32(%r10,%rax)
    add  $64, %rax
    jmp  .Lir_2
.Lir_1:
    cmp  %r11, %rax
    jge  .Lir_s
    vmovupd (%rbp,%rax), %ymm0
    vsubpd  (%rdi,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax)
    add  $32, %rax
    jmp  .Lir_1
.Lir_s:
    cmp  %rcx, %rax
    jge  .Lir_d
    vmovsd (%rbp,%rax), %xmm0
    vsubsd (%rdi,%rax), %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rax)
    add  $8, %rax
    jmp  .Lir_s
.Lir_d:

    /* rr = r.r */
    mov  %r12, %rdx
    mov  %r10, %rdi
    mov  %r10, %rsi
    call .Ldot
    vmovapd %xmm0, %xmm4

    /* p = r */
    mov  %r12, %rax
    shl  $3, %rax
    lea  (%r10,%rax), %rdi
    mov  %r12, %rcx
    shl  $3, %rcx
    mov  %rcx, %r11
    and  $-32, %r11
    mov  %r11, %r8
    sub  $64, %r8
    xor  %eax, %eax
.Lcp_2:
    cmp  %r8, %rax
    jg   .Lcp_1
    vmovupd (%r10,%rax), %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    vmovupd 32(%r10,%rax), %ymm1
    vmovupd %ymm1, 32(%rdi,%rax)
    add  $64, %rax
    jmp  .Lcp_2
.Lcp_1:
    cmp  %r11, %rax
    jge  .Lcp_s
    vmovupd (%r10,%rax), %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    add  $32, %rax
    jmp  .Lcp_1
.Lcp_s:
    cmp  %rcx, %rax
    jge  .Lcp_d
    vmovsd (%r10,%rax), %xmm0
    vmovsd %xmm0, (%rdi,%rax)
    add  $8, %rax
    jmp  .Lcp_s
.Lcp_d:

    /* iteration counter: skip loop entirely when iters == 0 */
    mov  (%rsp), %rax
    test %rax, %rax
    jz   .Lcg_done

    .p2align 4
.Lcg_iter:
    /* Ap = A*p */
    mov  %r12, %rax
    shl  $3, %rax
    lea  (%r10,%rax), %rsi
    lea  (%r10,%rax,2), %rdi
    call .Lmv

    /* alpha = rr / (p.Ap) */
    mov  %r12, %rax
    shl  $3, %rax
    mov  %r12, %rdx
    lea  (%r10,%rax), %rdi
    lea  (%r10,%rax,2), %rsi
    call .Ldot
    vdivsd %xmm0, %xmm4, %xmm5    /* xmm5 = alpha */
    vpxor  %xmm6, %xmm6, %xmm6
    vsubsd %xmm5, %xmm6, %xmm6    /* xmm6 = -alpha */

    /* x += alpha*p */
    mov  %r12, %rax
    shl  $3, %rax
    mov  %r12, %rdx
    lea  (%r10,%rax), %rsi
    mov  %rbx, %rdi
    vmovapd %xmm5, %xmm0
    call .Laxpy

    /* r -= alpha*Ap */
    mov  %r12, %rax
    shl  $3, %rax
    mov  %r12, %rdx
    mov  %r10, %rdi
    lea  (%r10,%rax,2), %rsi
    vmovapd %xmm6, %xmm0
    call .Laxpy

    /* rr_new = r.r ; beta = rr_new/rr ; rr = rr_new */
    mov  %r12, %rdx
    mov  %r10, %rdi
    mov  %r10, %rsi
    call .Ldot
    vdivsd %xmm4, %xmm0, %xmm7
    vmovapd %xmm0, %xmm4

    /* p = r + beta*p */
    mov  %r12, %rax
    shl  $3, %rax
    mov  %r12, %rdx
    lea  (%r10,%rax), %rdi
    mov  %r10, %rsi
    vmovapd %xmm7, %xmm0
    call .Laxpby

    mov  (%rsp), %rax
    sub  $1, %rax
    mov  %rax, (%rsp)
    jz   .Lcg_done
    jmp  .Lcg_iter

.Lcg_done:
    vmovapd %xmm4, %xmm0
    add  $16, %rsp
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

.size cg, .-cg

/* ---------------------------------------------------------------------------
 * .Lmv: dst = A*src (dst = rdi, src = rsi; rdi preserved).
 *   A: dst = 6*src (full array)
 *   B: per si-block (fixed i): subtract src[idx-nz] for j=1..ny-1 and
 *      src[idx+nz] for j=0..ny-2
 *   C: subtract src[idx-si] over [si,n) and src[idx+si] over [0,n-si)
 *   D: per nz-row: subtract src[k-1] (k>0) and src[k+1] (k<nz-1)
 * Uses rax,rcx,rdx,rdi,rsi,r8-r11,ymm0-1,ymm7; saves/restores r10.
 * ------------------------------------------------------------------------- */
    .p2align 4
.Lmv:
    push %r10
    mov  %r13, %rcx
    shl  $3, %rcx                 /* 8*nz */
    mov  %r14, %rdx
    shl  $3, %rdx                 /* 8*si */
    mov  %r12, %r8
    shl  $3, %r8                  /* 8*n */
    vmovapd .LC6(%rip), %ymm7

    /* Phase A: dst = 6*src */
    mov  %r8, %r11
    and  $-32, %r11
    mov  %r11, %r9
    sub  $64, %r9
    xor  %eax, %eax
.Lmv_A2:
    cmp  %r9, %rax
    jg   .Lmv_A1
    vmovupd (%rsi,%rax), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    vmovupd 32(%rsi,%rax), %ymm1
    vmulpd  %ymm7, %ymm1, %ymm1
    vmovupd %ymm1, 32(%rdi,%rax)
    add  $64, %rax
    jmp  .Lmv_A2
.Lmv_A1:
    cmp  %r11, %rax
    jge  .Lmv_As
    vmovupd (%rsi,%rax), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    add  $32, %rax
    jmp  .Lmv_A1
.Lmv_As:
    cmp  %r8, %rax
    jge  .Lmv_Adone
    vmovsd (%rsi,%rax), %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%rax)
    add  $8, %rax
    jmp  .Lmv_As
.Lmv_Adone:

    /* Phase B: j-direction, per block base r11 (byte offset), step rdx */
    xor  %r11d, %r11d
.Lmv_Bi:
    cmp  %r8, %r11
    jge  .Lmv_Bdone
    /* j-1 neighbour: off in [bb+8nz, bb+8si), src at off-8nz */
    lea  (%r11,%rcx), %rax
    mov  %r11, %r9
    add  %rdx, %r9
    sub  $32, %r9
    mov  %rsi, %r10
    sub  %rcx, %r10
.Lmv_Bjmv:
    cmp  %r9, %rax
    jg   .Lmv_Bjmt
    vmovupd (%r10,%rax), %ymm0
    vmovupd (%rdi,%rax), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax)
    add  $32, %rax
    jmp  .Lmv_Bjmv
.Lmv_Bjmt:
    mov  %r11, %r9
    add  %rdx, %r9
.Lmv_Bjmtl:
    cmp  %r9, %rax
    jge  .Lmv_Bjp
    vmovsd (%r10,%rax), %xmm0
    vmovsd (%rdi,%rax), %xmm1
    vsubsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax)
    add  $8, %rax
    jmp  .Lmv_Bjmtl
    /* j+1 neighbour: off in [bb, bb+8si-8nz), src at off+8nz */
.Lmv_Bjp:
    mov  %r11, %rax
    mov  %r11, %r9
    add  %rdx, %r9
    sub  %rcx, %r9
    sub  $32, %r9
    mov  %rsi, %r10
    add  %rcx, %r10
.Lmv_Bjpv:
    cmp  %r9, %rax
    jg   .Lmv_Bjpt
    vmovupd (%r10,%rax), %ymm0
    vmovupd (%rdi,%rax), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax)
    add  $32, %rax
    jmp  .Lmv_Bjpv
.Lmv_Bjpt:
    mov  %r11, %r9
    add  %rdx, %r9
    sub  %rcx, %r9
.Lmv_Bjptl:
    cmp  %r9, %rax
    jge  .Lmv_Bnext
    vmovsd (%r10,%rax), %xmm0
    vmovsd (%rdi,%rax), %xmm1
    vsubsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax)
    add  $8, %rax
    jmp  .Lmv_Bjptl
.Lmv_Bnext:
    add  %rdx, %r11
    jmp  .Lmv_Bi
.Lmv_Bdone:

    /* Phase C: i-direction (whole-array contiguous ranges) */
    /* minus: off in [8si, 8n) */
    mov  %rdx, %rax
    mov  %r8, %r9
    sub  $32, %r9
    mov  %rsi, %r10
    sub  %rdx, %r10
.Lmv_Cmv:
    cmp  %r9, %rax
    jg   .Lmv_Cmt
    vmovupd (%r10,%rax), %ymm0
    vmovupd (%rdi,%rax), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax)
    add  $32, %rax
    jmp  .Lmv_Cmv
.Lmv_Cmt:
    cmp  %r8, %rax
    jge  .Lmv_Cp
    vmovsd (%r10,%rax), %xmm0
    vmovsd (%rdi,%rax), %xmm1
    vsubsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax)
    add  $8, %rax
    jmp  .Lmv_Cmt
    /* plus: off in [0, 8n-8si) */
.Lmv_Cp:
    xor  %eax, %eax
    mov  %r8, %r9
    sub  %rdx, %r9
    sub  $32, %r9
    mov  %rsi, %r10
    add  %rdx, %r10
.Lmv_Cpv:
    cmp  %r9, %rax
    jg   .Lmv_Cpt
    vmovupd (%r10,%rax), %ymm0
    vmovupd (%rdi,%rax), %ymm1
    vsubpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi,%rax)
    add  $32, %rax
    jmp  .Lmv_Cpv
.Lmv_Cpt:
    mov  %r8, %r9
    sub  %rdx, %r9
.Lmv_Cptl:
    cmp  %r9, %rax
    jge  .Lmv_Cdone
    vmovsd (%r10,%rax), %xmm0
    vmovsd (%rdi,%rax), %xmm1
    vsubsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax)
    add  $8, %rax
    jmp  .Lmv_Cptl
.Lmv_Cdone:

    /* Phase D: k-direction, per nz-row. r11 = src row, r9 = dst row, r8 = 8nz */
    mov  %r13, %r8
    shl  $3, %r8
    mov  %r12, %rax
    shl  $3, %rax
    add  %rsi, %rax
    mov  %rax, %r10               /* src end */
    mov  %rsi, %r11
    mov  %rdi, %r9
.Lmv_Drow:
    /* vector lanes k0=1.. (rax = 8*k0 blocks of 4), limit = 8nz-40 */
    mov  $8, %eax
    mov  %r8, %rcx
    sub  $40, %rcx
.Lmv_Dvec:
    cmp  %rcx, %rax
    jg   .Lmv_Dv0
    vmovupd (%r11,%rax), %ymm0
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd -8(%r11,%rax), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r11,%rax), %ymm1
    vsubpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax)
    add  $32, %rax
    jmp  .Lmv_Dvec
    /* lane 0: no k-1 neighbour */
.Lmv_Dv0:
    vmovsd (%r11), %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    cmp  $2, %r13
    jl   .Lmv_Dl0
    vmovsd 8(%r11), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
.Lmv_Dl0:
    vmovsd %xmm0, (%r9)
    /* tail lanes k0..nz-2: both neighbours, limit = 8nz-16 */
    mov  %r8, %rcx
    sub  $16, %rcx
.Lmv_Dmid:
    cmp  %rcx, %rax
    jg   .Lmv_Dmd
    vmovsd (%r11,%rax), %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    vmovsd -8(%r11,%rax), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%r11,%rax), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%rax)
    add  $8, %rax
    jmp  .Lmv_Dmid
    /* last lane nz-1: no k+1 neighbour */
.Lmv_Dmd:
    cmp  $1, %r13
    je   .Lmv_Dskip
    vmovsd (%r11,%rax), %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    vmovsd -8(%r11,%rax), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r9,%rax)
.Lmv_Dskip:
    add  %r8, %r11
    add  %r8, %r9
    cmp  %r10, %r11
    jl   .Lmv_Drow
.Lmv_Ddone:
    pop  %r10
    ret

/* ---------------------------------------------------------------------------
 * .Ldot: xmm0 = sum src1[i]*src2[i], i = 0..rdx-1 (rdi, rsi pointers)
 * ------------------------------------------------------------------------- */
    .p2align 4
.Ldot:
    mov  %rdx, %rcx
    shl  $3, %rcx                 /* 8n */
    mov  %rcx, %r8
    and  $-32, %r8                /* vector end */
    mov  %r8, %r9
    sub  $64, %r9                 /* pair limit */
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3
    xor  %eax, %eax
.Ldt_2:
    cmp  %r9, %rax
    jg   .Ldt_1
    vmovupd (%rdi,%rax), %ymm0
    vmulpd  (%rsi,%rax), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    vmovupd 32(%rdi,%rax), %ymm0
    vmulpd  32(%rsi,%rax), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    add  $64, %rax
    jmp  .Ldt_2
.Ldt_1:
    cmp  %r8, %rax
    jge  .Ldt_s
    vmovupd (%rdi,%rax), %ymm0
    vmulpd  (%rsi,%rax), %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    add  $32, %rax
    jmp  .Ldt_1
.Ldt_s:
    cmp  %rcx, %rax
    jge  .Ldt_h
    vmovsd (%rdi,%rax), %xmm0
    vmulsd (%rsi,%rax), %xmm0, %xmm0
    vaddsd %xmm0, %xmm2, %xmm2
    add  $8, %rax
    jmp  .Ldt_s
.Ldt_h:
    vaddpd  %ymm3, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    ret

/* ---------------------------------------------------------------------------
 * .Laxpy: dst[i] += c*src[i]   (rdi dst, rsi src, xmm0 = c, rdx = n)
 * ------------------------------------------------------------------------- */
    .p2align 4
.Laxpy:
    vbroadcastsd %xmm0, %ymm3
    mov  %rdx, %rcx
    shl  $3, %rcx
    mov  %rcx, %r8
    and  $-32, %r8
    mov  %r8, %r9
    sub  $64, %r9
    xor  %eax, %eax
.Lax_2:
    cmp  %r9, %rax
    jg   .Lax_1
    vmovupd (%rsi,%rax), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  (%rdi,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    vmovupd 32(%rsi,%rax), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  32(%rdi,%rax), %ymm1, %ymm1
    vmovupd %ymm1, 32(%rdi,%rax)
    add  $64, %rax
    jmp  .Lax_2
.Lax_1:
    cmp  %r8, %rax
    jge  .Lax_s
    vmovupd (%rsi,%rax), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  (%rdi,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    add  $32, %rax
    jmp  .Lax_1
.Lax_s:
    cmp  %rcx, %rax
    jge  .Lax_d
    vmovsd (%rsi,%rax), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vaddsd (%rdi,%rax), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax)
    add  $8, %rax
    jmp  .Lax_s
.Lax_d:
    ret

/* ---------------------------------------------------------------------------
 * .Laxpby: dst[i] = src[i] + c*dst[i]   (rdi dst, rsi src, xmm0 = c, rdx = n)
 * ------------------------------------------------------------------------- */
    .p2align 4
.Laxpby:
    vbroadcastsd %xmm0, %ymm3
    mov  %rdx, %rcx
    shl  $3, %rcx
    mov  %rcx, %r8
    and  $-32, %r8
    mov  %r8, %r9
    sub  $64, %r9
    xor  %eax, %eax
.Laxb_2:
    cmp  %r9, %rax
    jg   .Laxb_1
    vmovupd (%rdi,%rax), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  (%rsi,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    vmovupd 32(%rdi,%rax), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  32(%rsi,%rax), %ymm1, %ymm1
    vmovupd %ymm1, 32(%rdi,%rax)
    add  $64, %rax
    jmp  .Laxb_2
.Laxb_1:
    cmp  %r8, %rax
    jge  .Laxb_s
    vmovupd (%rdi,%rax), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  (%rsi,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    add  $32, %rax
    jmp  .Laxb_1
.Laxb_s:
    cmp  %rcx, %rax
    jge  .Laxb_d
    vmovsd (%rdi,%rax), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vaddsd (%rsi,%rax), %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax)
    add  $8, %rax
    jmp  .Laxb_s
.Laxb_d:
    ret

    .section .rodata
    .balign 32
.LC6:
    .double 6.0, 6.0, 6.0, 6.0

    .section .note.GNU-stack,"",@progbits
