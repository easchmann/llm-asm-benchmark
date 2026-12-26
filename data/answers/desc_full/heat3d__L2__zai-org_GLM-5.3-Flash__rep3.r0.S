/* heat3d: two-way (C <-> B) 3D 7-point heat stencil, tsteps iterations.
 * Callable from C: void heat3d(long tsteps, long n, double *A, double *B)
 * Internals:
 *   - vectorizes over the fastest index k in blocks of 4 doubles (AVX),
 *     scalar (SSE2-class) loop handles the remainder.
 *   - register truth table used by the STENCIL macro:
 *       r8 = src base, r9 = dst base, r10 = n, r11 = steps (outer only),
 *       rbx = 8*n*n, rbp = -8*n*n,
 *       r12 = i, r13 = j, r14 = 8*n, r15 = byte offset of row (i,j)
 *       rax = -(8*n), rcx/rdx/rsi/rdi = scratch
 *       ymm15 = 0.125
 */
    .text
    .globl heat3d
    .type  heat3d,@function

/* ---------- one full stencil pass: dst = stencil(src) ---------- */
.macro STENCIL
    mov  %r10, %rax
    imul %r10, %rax            /* n*n */
    mov  %rax, %rbx
    shl  $3, %rbx              /* rbx = 8*n*n                     (row below) */
    mov  %rbx, %rbp
    neg  %rbp                  /* rbp = -8*n*n                    (row above) */
    mov  %r10, %r14
    shl  $3, %r14              /* r14 = 8*n                       (col next)  */

    vbroadcastsd .Lc125(%rip), %ymm15

    /* ---- i loop: 1 .. n-2 ---- */
    mov  $1, %r12
.Li_\@:
    mov  %r12, %rax
    imul %r10, %rax            /* i*n */
    inc  %rax
    imul %r10, %rax            /* (i*n+1)*n */
    shl  $3, %rax
    mov  %rax, %r15            /* r15 = byte offset of element (i,1,0) */
    mov  %r14, %rax
    neg  %rax                  /* rax = -8*n                       (col prev) */

    /* ---- j loop: 1 .. n-2 ---- */
    mov  $1, %r13
.Lj_\@:
    lea  (%r8, %r15), %rsi     /* rsi = &src[i][j][0] */
    lea  (%r9, %r15), %rdi     /* rdi = &dst[i][j][0] */

    /* ---- k loop, vector part: 4 doubles per iteration, k = 4b+1 .. 4b+4 ---- */
    lea  -2(%r10), %rcx
    shr  $2, %rcx              /* number of full 4-blocks */
    mov  $8, %edx              /* rdx = byte offset of k = 1 */
    test %rcx, %rcx
    jz   .Lktail_\@
.Lkvec_\@:
    vmovupd        (%rsi,%rbp), %ymm0      /* A[i-1][j][k..k+3] */
    vmovupd        (%rsi,%rbx), %ymm1      /* A[i+1][j][k..k+3] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd        (%rsi,%rax), %ymm1      /* A[i][j-1][k..k+3] */
    vmovupd        (%rsi,%r14), %ymm2      /* A[i][j+1][k..k+3] */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0             /* + left + right */
    vmovupd  -8(%rsi,%rdx), %ymm1           /* A[i][j][k-1 .. k+2] */
    vmovupd   8(%rsi,%rdx), %ymm2           /* A[i][j][k+1 .. k+4] */
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0             /* sum of 6 neighbours */
    vmovupd        (%rsi,%rdx), %ymm3       /* center */
    vaddpd  %ymm3, %ymm3, %ymm4             /* 2*center */
    vsubpd  %ymm4, %ymm0, %ymm0
    vsubpd  %ymm4, %ymm0, %ymm0
    vsubpd  %ymm4, %ymm0, %ymm0             /* sum6 - 6*center */
    vmulpd  %ymm15, %ymm0, %ymm0            /* * 0.125 */
    vaddpd  %ymm3, %ymm0, %ymm0             /* + center */
    vmovupd %ymm0, (%rdi,%rdx)
    add     $32, %rdx
    dec     %rcx
    jnz     .Lkvec_\@

    /* ---- k loop, scalar remainder: (n-2) & 3 elements ---- */
.Lktail_\@:
    lea  -2(%r10), %rcx
    and  $3, %rcx
    jz   .Lnextj_\@
.Lkscal_\@:
    movsd         (%rsi,%rbp), %xmm0
    addsd         (%rsi,%rbx), %xmm0
    movsd         (%rsi,%rax), %xmm1
    addsd         (%rsi,%r14), %xmm1
    addsd  %xmm1, %xmm0
    movsd  -8(%rsi,%rdx), %xmm1
    addsd   8(%rsi,%rdx), %xmm1
    addsd  %xmm1, %xmm0
    movsd         (%rsi,%rdx), %xmm2
    movsd  %xmm2, %xmm3
    addsd  %xmm3, %xmm3                     /* 2*center */
    subsd  %xmm3, %xmm0
    subsd  %xmm3, %xmm0
    subsd  %xmm3, %xmm0
    mulsd  %xmm15, %xmm0
    addsd  %xmm2, %xmm0
    movsd  %xmm0, (%rdi,%rdx)
    add    $8, %rdx
    dec    %rcx
    jnz    .Lkscal_\@

.Lnextj_\@:
    add  %r14, %r15            /* next j: offset += 8*n */
    inc  %r13
    lea  -1(%r10), %rcx
    cmp  %rcx, %r13
    jl   .Lj_\@
    /* next i */
    inc  %r12
    cmp  %rcx, %r12
    jl   .Li_\@
.Ldone_\@:
.endm

/* -------------------------- entry point -------------------------- */
heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r11            /* tsteps */
    mov  %rsi, %r10            /* n */
    mov  %rdx, %r8             /* A (source of first pass) */
    mov  %rcx, %r9             /* B (destination of first pass) */

.Lstep_loop:
    STENCIL                    /* B = stencil(A)  : src=%r8, dst=%r9 */
    xchg %r8, %r9
    STENCIL                    /* A = stencil(B)  : src=%r8, dst=%r9 */
    xchg %r8, %r9              /* restore A/B for next time step */
    dec  %r11
    jne  .Lstep_loop

    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata.cst8
    .align 8
.Lc125:
    .double 0.125
