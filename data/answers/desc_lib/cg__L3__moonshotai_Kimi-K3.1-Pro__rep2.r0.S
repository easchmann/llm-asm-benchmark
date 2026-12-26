/*
 * out[0:count] -= in[0:count].
 * The two pointer arguments are advanced.  count and all other GPRs
 * except rax are preserved.
 */
.macro SUB_ARRAY optr, iptr, cnt
    movq    \cnt, %rax
    cmpq    $4, %rax
    jb      2f
1:
    vmovupd (\optr), %ymm0
    vsubpd  (\iptr), %ymm0, %ymm0
    vmovupd %ymm0, (\optr)
    addq    $32, \optr
    addq    $32, \iptr
    subq    $4, %rax
    cmpq    $4, %rax
    jae     1b
2:
    testq   %rax, %rax
    jz      4f
3:
    vmovsd  (\optr), %xmm0
    vsubsd  (\iptr), %xmm0, %xmm0
    vmovsd  %xmm0, (\optr)
    addq    $8, \optr
    addq    $8, \iptr
    decq    %rax
    jnz     3b
4:
.endm

/* out[0:count] = 6 * in[0:count], with the same conventions. */
.macro SCALE6_ARRAY optr, iptr, cnt
    movq    \cnt, %rax
    cmpq    $4, %rax
    jb      2f
1:
    vmovupd (\iptr), %ymm0
    vmulpd  .LC6(%rip), %ymm0, %ymm0
    vmovupd %ymm0, (\optr)
    addq    $32, \optr
    addq    $32, \iptr
    subq    $4, %rax
    cmpq    $4, %rax
    jae     1b
2:
    testq   %rax, %rax
    jz      4f
3:
    vmovsd  (\iptr), %xmm0
    vmulsd  .LC6(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (\optr)
    addq    $8, \optr
    addq    $8, \iptr
    decq    %rax
    jnz     3b
4:
.endm

    .text
    .globl  cg
    .type   cg, @function

    .set L_NX,      -48
    .set L_NY,      -56
    .set L_NZ,      -64
    .set L_ITERS,   -72
    .set L_P,       -104
    .set L_Q,       -112
    .set L_STRIDEI, -120
    .set L_RR,      -128
    .set L_NEWRR,   -136
    .set L_ALPHA,   -144
    .set L_AU,      -152
    .set L_AO,      -160

cg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $120, %rsp

    movq    %rdi, %rbx              /* nx */
    movq    %rdi, L_NX(%rbp)
    movq    %rsi, L_NY(%rbp)
    movq    %rdx, L_NZ(%rbp)
    movq    %rcx, L_ITERS(%rbp)
    movq    %r8, %r12               /* b */
    movq    %r9, %r13               /* x */
    movq    16(%rbp), %r14          /* work, also residual r */

    /* strideI = ny*nz, n = nx*ny*nz. */
    movq    %rsi, %rax
    imulq   %rdx, %rax
    movq    %rax, L_STRIDEI(%rbp)
    imulq   %rdi, %rax
    movq    %rax, %r15              /* n */

    /* r = work, p = work+n, q = work+2*n. */
    leaq    (%r14,%rax,8), %rcx
    movq    %rcx, L_P(%rbp)
    leaq    (%rcx,%rax,8), %rdx
    movq    %rdx, L_Q(%rbp)

    /* q = A*x. */
    movq    %r13, %rdi
    movq    %rdx, %rsi
    call    .Lapply

    /* r = p = b-q, and form the initial residual norm. */
    movq    L_P(%rbp), %r11
    movq    L_Q(%rbp), %r10
    xorl    %eax, %eax
    xorpd   %xmm0, %xmm0
.Linitial_residual:
    movsd   (%r12,%rax,8), %xmm1
    subsd   (%r10,%rax,8), %xmm1
    movsd   %xmm1, (%r14,%rax,8)
    movsd   %xmm1, (%r11,%rax,8)
    movapd  %xmm1, %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rax
    cmpq    %r15, %rax
    jb      .Linitial_residual
    movsd   %xmm0, L_RR(%rbp)

    cmpq    $0, L_ITERS(%rbp)
    je      .Lreturn

    /* Stop cleanly if the supplied x is already an exact solution. */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jne     .Lcg_loop
    jp      .Lcg_loop
    jmp     .Lreturn

.Lcg_loop:
    /* q = A*p. */
    movq    L_P(%rbp), %rdi
    movq    L_Q(%rbp), %rsi
    call    .Lapply

    /* denom = p.q. */
    movq    L_P(%rbp), %r8
    movq    L_Q(%rbp), %r9
    xorl    %eax, %eax
    xorpd   %xmm0, %xmm0
.Ldenom_loop:
    movsd   (%r8,%rax,8), %xmm1
    mulsd   (%r9,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    cmpq    %r15, %rax
    jb      .Ldenom_loop

    /* alpha = rr/denom. */
    movsd   L_RR(%rbp), %xmm1
    divsd   %xmm0, %xmm1
    movsd   %xmm1, L_ALPHA(%rbp)
    movapd  %xmm1, %xmm7

    /* x += alpha*p, r -= alpha*q, and form the new r.r. */
    xorl    %eax, %eax
    xorpd   %xmm0, %xmm0
.Lupdate_loop:
    movsd   (%r8,%rax,8), %xmm1
    mulsd   %xmm7, %xmm1
    movsd   (%r13,%rax,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r13,%rax,8)

    movsd   (%r9,%rax,8), %xmm1
    mulsd   %xmm7, %xmm1
    movsd   (%r14,%rax,8), %xmm2
    subsd   %xmm1, %xmm2
    movsd   %xmm2, (%r14,%rax,8)

    movapd  %xmm2, %xmm3
    mulsd   %xmm3, %xmm3
    addsd   %xmm3, %xmm0
    incq    %rax
    cmpq    %r15, %rax
    jb      .Lupdate_loop

    movsd   %xmm0, L_NEWRR(%rbp)

    /* Exact convergence: avoid a subsequent 0/0 beta. */
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jne     .Lmake_beta
    jp      .Lmake_beta
    movsd   %xmm0, L_RR(%rbp)
    jmp     .Lreturn

.Lmake_beta:
    /* beta = new_rr/old_rr; p = r + beta*p. */
    movsd   L_NEWRR(%rbp), %xmm1
    divsd   L_RR(%rbp), %xmm1
    movq    L_P(%rbp), %r8
    xorl    %eax, %eax
.Lp_loop:
    movsd   (%r8,%rax,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%r14,%rax,8), %xmm2
    movsd   %xmm2, (%r8,%rax,8)
    incq    %rax
    cmpq    %r15, %rax
    jb      .Lp_loop

    movsd   L_NEWRR(%rbp), %xmm0
    movsd   %xmm0, L_RR(%rbp)
    subq    $1, L_ITERS(%rbp)
    jne     .Lcg_loop

.Lreturn:
    movsd   L_RR(%rbp), %xmm0
    vzeroupper
    addq    $120, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/*
 * Internal operator routine.  It is part of cg, not an external function.
 *
 *   rdi = u
 *   rsi = out
 *
 * out = A*u.  The operation is done as 6*u followed by each of the
 * three pairs of directional neighbor subtractions.
 */
.Lapply:
    movq    %rdi, L_AU(%rbp)
    movq    %rsi, L_AO(%rbp)

    /* out = 6*u. */
    movq    %rsi, %r8
    movq    %rdi, %r9
    movq    %r15, %rcx
    SCALE6_ARRAY %r8, %r9, %rcx

    /* i neighbors.  Valid indices form two contiguous ranges. */
    movq    L_STRIDEI(%rbp), %rcx
    cmpq    %r15, %rcx
    jae     .Lapply_j
    movq    %rcx, %rdx
    shlq    $3, %rdx

    /* For i>0: out[idx] -= u[idx-strideI]. */
    movq    %r15, %rcx
    subq    L_STRIDEI(%rbp), %rcx
    movq    L_AO(%rbp), %r8
    addq    %rdx, %r8
    movq    L_AU(%rbp), %r9
    SUB_ARRAY %r8, %r9, %rcx

    /* For i+1<nx: out[idx] -= u[idx+strideI]. */
    movq    %r15, %rcx
    subq    L_STRIDEI(%rbp), %rcx
    movq    L_AO(%rbp), %r8
    movq    L_AU(%rbp), %r9
    addq    %rdx, %r9
    SUB_ARRAY %r8, %r9, %rcx

.Lapply_j:
    movq    L_NY(%rbp), %rax
    cmpq    $1, %rax
    jbe     .Lapply_k

    /* Visit every grid row, tracking j to identify plane boundaries. */
    imulq   %rbx, %rax              /* total rows = nx*ny */
    movq    %rax, %rsi
    movq    L_AU(%rbp), %r10
    movq    L_AO(%rbp), %r11
    movq    L_NZ(%rbp), %rcx
    movq    %rcx, %rdx
    shlq    $3, %rdx                /* row size in bytes */
    xorl    %edi, %edi              /* j */

.Lapply_jrow:
    testq   %rdi, %rdi
    jz      .Lapply_jno_lower

    /* j>0: subtract the row at j-1. */
    movq    %r11, %r8
    movq    %r10, %r9
    subq    %rdx, %r9
    SUB_ARRAY %r8, %r9, %rcx

.Lapply_jno_lower:
    movq    L_NY(%rbp), %rax
    decq    %rax
    cmpq    %rax, %rdi
    je      .Lapply_jno_upper

    /* j+1<ny: subtract the row at j+1. */
    movq    %r11, %r8
    movq    %r10, %r9
    addq    %rdx, %r9
    SUB_ARRAY %r8, %r9, %rcx

.Lapply_jno_upper:
    addq    %rdx, %r10
    addq    %rdx, %r11
    incq    %rdi
    cmpq    L_NY(%rbp), %rdi
    jne     .Lapply_jsame_plane
    xorl    %edi, %edi
.Lapply_jsame_plane:
    decq    %rsi
    jnz     .Lapply_jrow

.Lapply_k:
    movq    L_NZ(%rbp), %rax
    cmpq    $1, %rax
    jbe     .Lapply_done

    movq    L_NY(%rbp), %rsi
    imulq   %rbx, %rsi              /* nx*ny rows */
    movq    L_AU(%rbp), %r10
    movq    L_AO(%rbp), %r11
    movq    %rax, %rdx
    shlq    $3, %rdx                /* row size in bytes */
    leaq    -1(%rax), %rcx          /* nz-1 elements per direction */

.Lapply_krow:
    /* k>0: out[k] -= u[k-1]. */
    leaq    8(%r11), %r8
    movq    %r10, %r9
    SUB_ARRAY %r8, %r9, %rcx

    /* k+1<nz: out[k] -= u[k+1]. */
    movq    %r11, %r8
    leaq    8(%r10), %r9
    SUB_ARRAY %r8, %r9, %rcx

    addq    %rdx, %r10
    addq    %rdx, %r11
    decq    %rsi
    jnz     .Lapply_krow

.Lapply_done:
    vzeroupper
    ret

    .size cg, .-cg

    .section .rodata
    .balign 32
.LC6:
    .double 6.0, 6.0, 6.0, 6.0

    .section .note.GNU-stack,"",@progbits
