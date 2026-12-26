/* gemm: C = beta*C + alpha*A*B  (row-major, double precision)
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 *   rdi = ni        xmm0 = alpha      rcx = C   (ni x nj, in/out)
 *   rsi = nj        xmm1 = beta       r8  = A   (ni x nk)
 *   rdx = nk                          r9  = B   (nk x nj)
 *
 * Evaluation order matches the reference:
 *   for i:  C[i,:] *= beta
 *           for k:  C[i,:] += (alpha*A[i,k]) * B[k,:]
 *
 * The k loop is unrolled 4x so each C vector is loaded/stored once per four
 * k values; the j loop is vectorised 4 doubles wide with AVX, and nj % 4
 * leftovers are handled with vmaskmovpd.  Only vmulpd/vaddpd are used
 * (no FMA), keeping the arithmetic identical to the scalar reference.
 *
 * NOTE: the scratch slots are addressed off %rsp (allocated *below* the
 * pushed callee-saved registers) so they cannot overwrite the saved copies.
 */

    .text
    .globl  gemm
    .type   gemm, @function

/* ---- scratch frame, relative to %rsp (96 bytes reserved) ---- */
#define OFF_C     0          /* current C row pointer        */
#define OFF_A     8          /* current A row pointer        */
#define OFF_B    16          /* B base pointer               */
#define OFF_RB   24          /* rowbytes = nj*8              */
#define OFF_VB   32          /* vecbytes = (nj & ~3)*8       */
#define OFF_REM  40          /* rem = nj & 3                 */
#define OFF_NK   48          /* nk                           */
#define OFF_I    56          /* remaining i iterations       */
#define OFF_AS   64          /* A row stride = nk*8          */

gemm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $96, %rsp

    testq   %rdi, %rdi              /* ni <= 0 ? */
    jle     .Lret
    testq   %rsi, %rsi              /* nj <= 0 ? */
    jle     .Lret

    vbroadcastsd %xmm0, %ymm14      /* alpha, broadcast (live throughout) */
    vbroadcastsd %xmm1, %ymm15      /* beta,  broadcast (live throughout) */

    movq    %rdi, OFF_I(%rsp)
    movq    %rdx, OFF_NK(%rsp)
    movq    %rcx, OFF_C(%rsp)
    movq    %r8,  OFF_A(%rsp)
    movq    %r9,  OFF_B(%rsp)

    leaq    0(,%rsi,8), %rax
    movq    %rax, OFF_RB(%rsp)      /* nj*8 */
    leaq    0(,%rdx,8), %rax
    movq    %rax, OFF_AS(%rsp)      /* nk*8 */

    movq    %rsi, %rax
    andq    $-4, %rax
    shlq    $3, %rax
    movq    %rax, OFF_VB(%rsp)      /* (nj & ~3)*8 */

    movq    %rsi, %rax
    andq    $3, %rax
    movq    %rax, OFF_REM(%rsp)     /* nj & 3 */
    shlq    $5, %rax
    leaq    .Lmasks(%rip), %r11
    vmovdqu (%r11,%rax), %ymm13     /* tail lane mask */

/* ============================ i loop ============================ */
.Li_loop:
    movq    OFF_C(%rsp),   %r14     /* C row base                */
    movq    OFF_VB(%rsp),  %rbx     /* vecbytes                  */
    movq    OFF_REM(%rsp), %r15     /* rem                       */
    movq    OFF_RB(%rsp),  %r12     /* row stride (bytes) for B and C */

/* ---- C[i,:] *= beta ---- */
    xorl    %eax, %eax
    cmpq    %rbx, %rax
    jge     .Lsc_tail
.Lsc_vec:
    vmovupd (%r14,%rax), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax)
    addq    $32, %rax
    cmpq    %rbx, %rax
    jl      .Lsc_vec
.Lsc_tail:
    testq   %r15, %r15
    je      .Lsc_done
    vmaskmovpd (%r14,%rbx), %ymm13, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmaskmovpd %ymm0, %ymm13, (%r14,%rbx)
.Lsc_done:

/* ---- accumulate over k ---- */
    movq    OFF_NK(%rsp), %r10      /* k counter */
    testq   %r10, %r10
    jle     .Lk_done
    movq    OFF_B(%rsp), %r9        /* B row k  */
    movq    OFF_A(%rsp), %r11       /* &A[i*nk] */

    cmpq    $4, %r10
    jl      .Lk1_outer

/* ---------------- k unrolled by 4 ---------------- */
.Lk4_outer:
    vbroadcastsd  0(%r11), %ymm8
    vbroadcastsd  8(%r11), %ymm9
    vbroadcastsd 16(%r11), %ymm10
    vbroadcastsd 24(%r11), %ymm11
    vmulpd  %ymm14, %ymm8,  %ymm8   /* alpha*A[i,k+0] */
    vmulpd  %ymm14, %ymm9,  %ymm9   /* alpha*A[i,k+1] */
    vmulpd  %ymm14, %ymm10, %ymm10  /* alpha*A[i,k+2] */
    vmulpd  %ymm14, %ymm11, %ymm11  /* alpha*A[i,k+3] */

    leaq    (%r9,%r12),  %rsi       /* B row k+1 */
    leaq    (%rsi,%r12), %rdi       /* B row k+2 */
    leaq    (%rdi,%r12), %rcx       /* B row k+3 */

    xorl    %eax, %eax
    cmpq    %rbx, %rax
    jge     .Lk4_tail
.Lk4_vec:
    vmovupd (%r14,%rax), %ymm0
    vmovupd (%r9,%rax),  %ymm1
    vmovupd (%rsi,%rax), %ymm2
    vmovupd (%rdi,%rax), %ymm3
    vmovupd (%rcx,%rax), %ymm4
    vmulpd  %ymm8,  %ymm1, %ymm1
    vaddpd  %ymm1,  %ymm0, %ymm0
    vmulpd  %ymm9,  %ymm2, %ymm2
    vaddpd  %ymm2,  %ymm0, %ymm0
    vmulpd  %ymm10, %ymm3, %ymm3
    vaddpd  %ymm3,  %ymm0, %ymm0
    vmulpd  %ymm11, %ymm4, %ymm4
    vaddpd  %ymm4,  %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax)
    addq    $32, %rax
    cmpq    %rbx, %rax
    jl      .Lk4_vec
.Lk4_tail:
    testq   %r15, %r15
    je      .Lk4_next
    vmaskmovpd (%r14,%rbx), %ymm13, %ymm0
    vmaskmovpd (%r9,%rbx),  %ymm13, %ymm1
    vmaskmovpd (%rsi,%rbx), %ymm13, %ymm2
    vmaskmovpd (%rdi,%rbx), %ymm13, %ymm3
    vmaskmovpd (%rcx,%rbx), %ymm13, %ymm4
    vmulpd  %ymm8,  %ymm1, %ymm1
    vaddpd  %ymm1,  %ymm0, %ymm0
    vmulpd  %ymm9,  %ymm2, %ymm2
    vaddpd  %ymm2,  %ymm0, %ymm0
    vmulpd  %ymm10, %ymm3, %ymm3
    vaddpd  %ymm3,  %ymm0, %ymm0
    vmulpd  %ymm11, %ymm4, %ymm4
    vaddpd  %ymm4,  %ymm0, %ymm0
    vmaskmovpd %ymm0, %ymm13, (%r14,%rbx)
.Lk4_next:
    leaq    (%rcx,%r12), %r9        /* B row k+4 */
    addq    $32, %r11               /* A[i,k] += 4 doubles */
    subq    $4, %r10
    cmpq    $4, %r10
    jge     .Lk4_outer

    testq   %r10, %r10
    jle     .Lk_done

/* ---------------- leftover k, one at a time ---------------- */
.Lk1_outer:
    vbroadcastsd (%r11), %ymm8
    vmulpd  %ymm14, %ymm8, %ymm8    /* alpha*A[i,k] */

    xorl    %eax, %eax
    cmpq    %rbx, %rax
    jge     .Lk1_tail
.Lk1_vec:
    vmovupd (%r14,%rax), %ymm0
    vmovupd (%r9,%rax),  %ymm1
    vmulpd  %ymm8, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rax)
    addq    $32, %rax
    cmpq    %rbx, %rax
    jl      .Lk1_vec
.Lk1_tail:
    testq   %r15, %r15
    je      .Lk1_next
    vmaskmovpd (%r14,%rbx), %ymm13, %ymm0
    vmaskmovpd (%r9,%rbx),  %ymm13, %ymm1
    vmulpd  %ymm8, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmaskmovpd %ymm0, %ymm13, (%r14,%rbx)
.Lk1_next:
    addq    %r12, %r9               /* next B row */
    addq    $8,   %r11              /* next A element */
    decq    %r10
    jg      .Lk1_outer

.Lk_done:
/* ---- advance to next row of C and A ---- */
    movq    OFF_C(%rsp), %rax
    addq    %r12, %rax
    movq    %rax, OFF_C(%rsp)
    movq    OFF_A(%rsp), %rax
    addq    OFF_AS(%rsp), %rax
    movq    %rax, OFF_A(%rsp)
    decq    OFF_I(%rsp)
    jg      .Li_loop

.Lret:
    vzeroupper
    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   gemm, .-gemm

    .section .rodata
    .align  32
.Lmasks:
    .quad   0,  0,  0, 0            /* rem = 0 (unused) */
    .quad  -1,  0,  0, 0            /* rem = 1 */
    .quad  -1, -1,  0, 0            /* rem = 2 */
    .quad  -1, -1, -1, 0            /* rem = 3 */

    .section .note.GNU-stack,"",@progbits
