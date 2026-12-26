/* cg( nx, ny, nz, iters, b, x, work ): iters iterations of unpreconditioned
 * conjugate gradient for the 3D 7-point Laplacian on nx x ny x nz grid.
 * Scratch in work: r = work[0..n), p = work[n..2n), Ap = work[2n..3n).
 * Assembler: GNU as, AT&T syntax, x86-64 System V.  Uses AVX (no AVX-512).
 * Internal helpers are part of this function; no external calls are made. */

    .text
    .globl cg
    .type  cg, @function

cg:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    sub  $16, %rsp                /* local: (%rsp) = iters ; work arg at 64(%rsp) */

    /* r12 = n = nx*ny*nz ; r13 = nz ; r14 = ny*nz ; rbp = b ; rbx = x ; r10 = work */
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

    /* Ap = A*x  (scratch) */
    mov  %r12, %rax
    shl  $3, %rax
    lea  (%r10,%rax,2), %rdi      /* Ap = work + 2n */
    mov  %rbx, %rsi
    call .Lmv

    /* r = b - Ap */
    mov  %r12, %rcx
    shl  $3, %rcx                 /* end = 8n bytes */
    mov  %r12, %r11
    shl  $4, %r11
    add  %r10, %r11               /* Ap base */
    xor  %eax, %eax
.Lcg_irv:
    cmp  %rcx, %rax
    jg   .Lcg_irt
    vmovupd (%rbp,%rax), %ymm0
    vsubpd (%r11,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rax)
    add  $32, %rax
    jmp  .Lcg_irv
.Lcg_irt:
    cmp  %rcx, %rax
    jge  .Lcg_ird
    vmovsd (%rbp,%rax), %xmm0
    vmovsd (%r11,%rax), %xmm1
    vsubsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rax)
    add  $8, %rax
    jmp  .Lcg_irt
.Lcg_ird:

    /* rr = r.r */
    mov  %r12, %rdx
    mov  %r10, %rdi
    mov  %r10, %rsi
    call .Ldot
    vmovapd %xmm0, %xmm8          /* xmm8 = rr */

    /* p = r (copy into middle third) */
    mov  %r12, %rax
    shl  $3, %rax
    mov  %rax, %rcx
    lea  (%r10,%rax), %r11        /* p base */
    xor  %eax, %eax
.Lcg_cpv:
    cmp  %rcx, %rax
    jg   .Lcg_cpt
    vmovupd (%r10,%rax), %ymm0
    vmovupd %ymm0, (%r11,%rax)
    add  $32, %rax
    jmp  .Lcg_cpv
.Lcg_cpt:
    cmp  %rcx, %rax
    jge  .Lcg_cpd
    vmovsd (%r10,%rax), %xmm0
    vmovsd %xmm0, (%r11,%rax)
    add  $8, %rax
    jmp  .Lcg_cpt
.Lcg_cpd:

    /* CG iteration loop */
.Lcg_iter:
    /* Ap = A*p */
    mov  %r12, %rax
    shl  $3, %rax
    lea  (%r10,%rax), %rsi        /* p */
    lea  (%r10,%rax,2), %rdi      /* Ap */
    call .Lmv

    /* pAp = p.Ap ; alpha = rr / pAp */
    mov  %r12, %rax
    shl  $3, %rax
    mov  %r12, %rdx
    lea  (%r10,%rax), %rdi
    lea  (%r10,%rax,2), %rsi
    call .Ldot
    vdivsd %xmm0, %xmm8, %xmm9    /* xmm9 = alpha */
    vpxor  %xmm10, %xmm10, %xmm10
    vsubsd %xmm9, %xmm10, %xmm10  /* xmm10 = -alpha */

    /* x += alpha*p */
    mov  %r12, %rax
    shl  $3, %rax
    mov  %rbx, %rdi
    mov  %r12, %rdx
    lea  (%r10,%rax), %rsi
    vmovapd %xmm9, %xmm0
    call .Laxpy

    /* r -= alpha*Ap  (via adding -alpha*Ap) */
    mov  %r12, %rax
    shl  $3, %rax
    mov  %r10, %rdi
    mov  %r12, %rdx
    lea  (%r10,%rax,2), %rsi
    vmovapd %xmm10, %xmm0
    call .Laxpy

    /* rr_new = r.r ; beta = rr_new / rr ; rr = rr_new */
    mov  %r12, %rdx
    mov  %r10, %rdi
    mov  %r10, %rsi
    call .Ldot
    vdivsd %xmm8, %xmm0, %xmm11
    vmovapd %xmm0, %xmm8

    /* p = r + beta*p */
    mov  %r12, %rax
    shl  $3, %rax
    mov  %r12, %rdx
    lea  (%r10,%rax), %rdi
    mov  %r10, %rsi
    vmovapd %xmm11, %xmm0
    call .Laxpby

    mov  (%rsp), %rax
    sub  $1, %rax
    mov  %rax, (%rsp)
    jnz  .Lcg_iter

    vmovapd %xmm8, %xmm0          /* return final r.r */
    add  $16, %rsp
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

.size cg, .-cg

/* ---------------------------------------------------------------------------
 * .Lmv: dst = A*src, computed in phases:
 *   A: dst = 6*src (full array, 4-wide)
 *   B: per nx-block: subtract src[idx-nz] over j-ranges and src[idx+nz]
 *   C: subtract src[idx-si] over [si,n) and src[idx+si] over [0,n-si)
 *   D: per nz-row: subtract a[k-1] (k>0) and a[k+1] (k<nz-1)
 * Entry: rdi = dst, rsi = src.  Uses rax,rcx,rdx,r8-r11,ymm0-1,ymm7.
 * Preserves rbx,rbp,r10(pushed),r12-r14,xmm8+.
 * ------------------------------------------------------------------------- */
.Lmv:
    push %r10
    vmovapd .LC6(%rip), %ymm7
    mov  %r13, %rcx
    shl  $3, %rcx                 /* 8*nz  bytes */
    mov  %r14, %rdx
    shl  $3, %rdx                 /* 8*si  bytes */
    mov  %r12, %r8
    shl  $3, %r8                  /* 8*n   bytes */

    /* Phase A: dst = 6*src */
    xor  %eax, %eax
    mov  %r8, %r9
    sub  $32, %r9
.Lmv_Av:
    cmp  %r9, %rax
    jg   .Lmv_At
    vmovupd (%rsi,%rax), %ymm0
    vmulpd %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    add  $32, %rax
    jmp  .Lmv_Av
.Lmv_At:
    cmp  %r8, %rax
    jge  .Lmv_Adone
    vmovsd (%rsi,%rax), %xmm0
    vmulsd %xmm7, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%rax)
    add  $8, %rax
    jmp  .Lmv_At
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
    vsubpd %ymm0, %ymm1, %ymm1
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
    vsubpd %ymm0, %ymm1, %ymm1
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

    /* Phase C: i-direction (whole-array contiguous ranges), src shifted by rdx */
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
    vsubpd %ymm0, %ymm1, %ymm1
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
    vsubpd %ymm0, %ymm1, %ymm1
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
    /* vector lanes k0=1..nz-5 (rax = 8*k0), limit = 8nz-40 */
    mov  $8, %eax
    mov  %r8, %rcx
    sub  $40, %rcx
.Lmv_Dvec:
    cmp  %rcx, %rax
    jg   .Lmv_Dv0
    vmovupd (%r11,%rax), %ymm0
    vmulpd %ymm7, %ymm0, %ymm0
    vmovupd -8(%r11,%rax), %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
    vmovupd 8(%r11,%rax), %ymm1
    vsubpd %ymm1, %ymm0, %ymm0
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
.Ldot:
    mov  %rdx, %rcx
    shl  $3, %rcx
    mov  %rcx, %r8
    and  $-32, %r8
    vxorpd %ymm2, %ymm2, %ymm2
    xor  %eax, %eax
.Ldot_v:
    cmp  %r8, %rax
    jge  .Ldot_t
    vmovupd (%rdi,%rax), %ymm0
    vmovupd (%rsi,%rax), %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm0, %ymm2, %ymm2
    add  $32, %rax
    jmp  .Ldot_v
.Ldot_t:
    cmp  %rcx, %rax
    jge  .Ldot_h
    vmovsd (%rdi,%rax), %xmm0
    vmovsd (%rsi,%rax), %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm2, %xmm2
    add  $8, %rax
    jmp  .Ldot_t
.Ldot_h:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    ret

/* ---------------------------------------------------------------------------
 * .Laxpy: dst[i] += c*src[i]   (rdi dst, rsi src, xmm0 = c, rdx = n)
 * ------------------------------------------------------------------------- */
.Laxpy:
    vbroadcastsd %xmm0, %ymm3
    mov  %rdx, %rcx
    shl  $3, %rcx
    mov  %rcx, %r8
    and  $-32, %r8
    xor  %eax, %eax
.Lax_v:
    cmp  %r8, %rax
    jge  .Lax_t
    vmovupd (%rsi,%rax), %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vaddpd (%rdi,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    add  $32, %rax
    jmp  .Lax_v
.Lax_t:
    cmp  %rcx, %rax
    jge  .Lax_done
    vmovsd (%rsi,%rax), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vmovsd (%rdi,%rax), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi,%rax)
    add  $8, %rax
    jmp  .Lax_t
.Lax_done:
    ret

/* ---------------------------------------------------------------------------
 * .Laxpby: dst[i] = src[i] + c*dst[i]   (rdi dst, rsi src, xmm0 = c, rdx = n)
 * ------------------------------------------------------------------------- */
.Laxpby:
    vbroadcastsd %xmm0, %ymm3
    mov  %rdx, %rcx
    shl  $3, %rcx
    mov  %rcx, %r8
    and  $-32, %r8
    xor  %eax, %eax
.Laxb_v:
    cmp  %r8, %rax
    jge  .Laxb_t
    vmovupd (%rdi,%rax), %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vaddpd (%rsi,%rax), %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rax)
    add  $32, %rax
    jmp  .Laxb_v
.Laxb_t:
    cmp  %rcx, %rax
    jge  .Laxb_done
    vmovsd (%rdi,%rax), %xmm1
    vmulsd %xmm3, %xmm1, %xmm1
    vmovsd (%rsi,%rax), %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rax)
    add  $8, %rax
    jmp  .Laxb_t
.Laxb_done:
    ret

    .section .rodata
    .balign 32
.LC6:
    .double 6.0, 6.0, 6.0, 6.0

    .section .note.GNU-stack,"",@progbits
