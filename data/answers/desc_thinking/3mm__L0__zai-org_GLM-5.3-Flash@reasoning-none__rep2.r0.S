# ============================================================================
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B, double *F,
#          const double *C, const double *D, double *G);
#
# Row-major matrices: element (i,j) of a matrix with c columns is at [i*c+j].
#     E = A * B        A: ni x nk,  B: nk x nj,  E: ni x nj
#     F = C * D        C: nj x nm,  D: nm x nl,  F: nj x nl
#     G = E * F        E: ni x nj,  F: nj x nl,  G: ni x nl
#
# GNU assembler, AT&T syntax, System V AMD64 ABI, Linux.
# Uses 256-bit AVX to vectorize the j loop (8-wide / 4-wide / scalar paths).
# Every output element performs one multiplication and one addition per k,
# with k in ascending order, exactly like the reference loops, so results
# are bit-identical to the scalar reference code.  E and F are used as
# scratch (each output row is zeroed before being accumulated); G is fully
# written.  No external calls, no AVX-512.
# ============================================================================

    .text
    .globl mm3
    .type mm3, @function

# ----------------------------------------------------------------------------
# macro GEMM rows, inner, cols
#
# Register names are passed as parameters; the three base pointers are
# preset by the caller in:
#     %r9  = L base (rows x inner, row-major; row stride = inner)
#     %r11 = R base (inner x cols, row-major; row stride = cols)
#     %r10 = O base (rows x cols, row-major; row stride = cols)
# On exit:
#     O[i][j] = sum_{k=0}^{inner-1} L[i][k] * R[k][j]
#
# Clobbers: rax, rcx, rdx, rsi, rdi, r8-r11, xmm0-xmm4, ymm8
# Preserves: rbx, rbp, r12-r15
# ----------------------------------------------------------------------------
.macro GEMM rows, inner, cols
    movq \rows, %rcx                 /* row counter */
    movq \inner, %rdi                /* k limit, also L row stride */
    movq \cols, %rsi                 /* column count, also R/O row stride */
    .p2align 4
.Lrow_\@:
    /* ---- zero this output row (contents are fully recomputed) ---- */
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %xmm1, %xmm1, %xmm1
    movq %rsi, %rax                  /* rem = cols */
.Lz_chunk_\@:
    cmpq $4, %rax
    jb .Lz_tail_\@
.Lz_par4_\@:
    subq $4, %rax
    vmovupd %ymm0, (%r10, %rax, 8)
    cmpq $4, %rax
    jae .Lz_par4_\@
.Lz_tail_\@:
    testq %rax, %rax
    je .Lkset_\@
.Lz_par1_\@:
    decq %rax
    vmovsd %xmm1, (%r10, %rax, 8)
    testq %rax, %rax
    jne .Lz_par1_\@
.Lkset_\@:
    movq %r11, %r8                   /* R row pointer, fresh for every output row */
    xorl %edx, %edx                  /* k = 0 */
    .p2align 4
    /* ---- O[i][j] += L[i][k] * R[k][j] for every k ---- */
.Lk_loop_\@:
    vbroadcastsd (%r9, %rdx, 8), %ymm8   /* b = L[i][k] into all 4 lanes */
    movq %rsi, %rax                  /* rem = cols */
    .p2align 4
.Lax_8_\@:                           /* 8 doubles per iteration */
    cmpq $8, %rax
    jb .Lax_4_\@
    subq $8, %rax
    vmovupd (%r8, %rax, 8), %ymm1
    vmulpd %ymm8, %ymm1, %ymm1
    vmovupd (%r10, %rax, 8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10, %rax, 8)
    vmovupd 32(%r8, %rax, 8), %ymm3
    vmulpd %ymm8, %ymm3, %ymm3
    vmovupd 32(%r10, %rax, 8), %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, 32(%r10, %rax, 8)
    jmp .Lax_8_\@
.Lax_4_\@:                           /* 4 doubles per iteration */
    cmpq $4, %rax
    jb .Lax_tail_\@
.Lax_par4_\@:
    subq $4, %rax
    vmovupd (%r8, %rax, 8), %ymm1
    vmulpd %ymm8, %ymm1, %ymm1
    vmovupd (%r10, %rax, 8), %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10, %rax, 8)
    cmpq $4, %rax
    jae .Lax_par4_\@
.Lax_tail_\@:                        /* scalar remainder */
    testq %rax, %rax
    je .Lax_kend_\@
.Lax_par1_\@:
    decq %rax
    vmovsd (%r8, %rax, 8), %xmm1
    vmulsd %xmm8, %xmm1, %xmm1
    vmovsd (%r10, %rax, 8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r10, %rax, 8)
    testq %rax, %rax
    jne .Lax_par1_\@
.Lax_kend_\@:
    leaq (%r8, %rsi, 8), %r8         /* advance to next row of R */
    incq %rdx
    cmpq %rdi, %rdx
    jb .Lk_loop_\@
    leaq (%r9, %rdi, 8), %r9         /* advance to next row of L */
    leaq (%r10, %rsi, 8), %r10       /* advance to next row of O */
    decq %rcx
    jne .Lrow_\@
.endm

# ----------------------------------------------------------------------------
# void mm3(...)
# Register/stack arguments on entry (SysV):
#   rdi=ni  rsi=nj  rdx=nk  rcx=nl  r8=nm  r9=E
#   stack: [rsp+8]=A  +16=B  +24=F  +32=C  +40=D  +48=G
# ----------------------------------------------------------------------------
    .p2align 4
mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r9                        /* stash E for the third product */

    movq %rdi, %rbx                  /* ni */
    movq %rsi, %rbp                  /* nj */
    movq %rdx, %r12                  /* nk */
    movq %rcx, %r13                  /* nl */
    movq %r8,  %r14                  /* nm */
    /* after the 7 pushes: [rsp]=E, A=64 B=72 F=80 C=88 D=96 G=104 (%rsp) */

    /* ---- E = A * B : rows=ni, inner=nk, cols=nj ------------------------ */
    movq %r9, %r10                   /* O = E */
    movq 64(%rsp), %r9               /* L = A */
    movq 72(%rsp), %r11              /* R = B */
    GEMM %rbx, %r12, %rbp

    /* ---- F = C * D : rows=nj, inner=nm, cols=nl ------------------------ */
    movq 88(%rsp), %r9               /* L = C */
    movq 96(%rsp), %r11              /* R = D */
    movq 80(%rsp), %r10              /* O = F */
    GEMM %rbp, %r14, %r13

    /* ---- G = E * F : rows=ni, inner=nj, cols=nl ------------------------ */
    movq (%rsp), %r9                 /* L = E (saved at entry) */
    movq 80(%rsp), %r11              /* R = F */
    movq 104(%rsp), %r10             /* O = G */
    GEMM %rbx, %rbp, %r13

    vzeroupper
    popq %r9
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size mm3, .-mm3

    .section .note.GNU-stack, "", @progbits
