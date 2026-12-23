/*
 * bicg - BiCG kernel
 *
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * A is n x m row-major. s and p have m elements; q and r have n elements.
 * Computes s = A^T * r  and  q = A * p.
 */
#include <asm/asm.h>

.text
.global bicg
.type   bicg, @function

bicg:
    /* ----- prologue: save callee-saved registers ----- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ----- move arguments into callee-saved registers ----- */
    movq    %rdi, %r12          /* m  */
    movq    %rsi, %r13          /* n  */
    movq    %rdx, %r14          /* A  */
    movq    %rcx, %r15          /* s  */
    movq    %r8,  %rbx          /* q  */
    movq    %r9,  %rbp          /* p  */
    movq    56(%rsp), %r10      /* r  (7th arg, after 6 pushes = 48 bytes + 8 for ret addr) */

    /* ----- precompute constants ----- */
    movq    %r12, %r11          /* row_stride = m */
    shlq    $3, %r11            /* row_stride *= 8 (bytes) */

    movq    %r12, %rcx          /* col_limit = (m-4)*8 */
    subq    $4, %rcx
    shlq    $3, %rcx            /* signed, negative if m<4 */

    /* ============================================================
     * First computation: s = A^T * r
     * ============================================================ */
    /* outer loop over column blocks of 4 (j = 0,4,8,...) */
    xorq    %r8, %r8            /* column byte offset = 0 */

.Lvec_col_loop:
    cmpq    %rcx, %r8
    jg      .Lscalar_col_start  /* signed compare, skip if m<4 */

    vxorpd  %ymm0, %ymm0, %ymm0 /* accumulator = 0 */

    xorq    %rax, %rax          /* row index i = 0 */
    movq    %r10, %r9           /* r_ptr = r_base */
    movq    %r14, %rsi          /* row_ptr = A_base */

.Lvec_row_loop:
    vbroadcastsd (%r9), %ymm1           /* broadcast r[i] */
    vmovupd    (%rsi,%r8), %ymm2        /* load 4 elements A[i*m + j .. j+3] */
    vmulpd     %ymm1, %ymm2, %ymm2      /* multiply by r[i] */
    vaddpd     %ymm2, %ymm0, %ymm0      /* accumulate */

    addq    $8, %r9                     /* r_ptr++ */
    addq    %r11, %rsi                  /* row_ptr += row_stride */
    incq    %rax
    cmpq    %r13, %rax
    jl      .Lvec_row_loop

    vmovupd %ymm0, (%r15,%r8)           /* store 4 results to s[j..j+3] */

    addq    $32, %r8                    /* j += 4 (bytes) */
    jmp     .Lvec_col_loop

/* ----- remainder columns (scalar) ----- */
.Lscalar_col_start:
    movq    %r8, %rax
    shrq    $3, %rax                    /* column index j = col_offset/8 */

.Lscalar_col_loop:
    cmpq    %r12, %rax
    jge     .Lfirst_done                /* j >= m ? done */

    xorpd   %xmm0, %xmm0                /* accumulator = 0 */
    xorq    %rcx, %rcx                  /* row index i = 0 */
    movq    %r14, %rsi                  /* row_ptr = A_base */

.Lscalar_row_loop:
    cmpq    %r13, %rcx
    jge     .Lscalar_row_done

    movsd   (%rsi,%rax,8), %xmm1        /* A[i*m + j] */
    mulsd   (%r10,%rcx,8), %xmm1        /* *= r[i] */
    addsd   %xmm1, %xmm0                /* accumulate */

    addq    %r11, %rsi                  /* row_ptr += row_stride */
    incq    %rcx
    jmp     .Lscalar_row_loop

.Lscalar_row_done:
    movsd   %xmm0, (%r15,%rax,8)        /* s[j] = sum */
    incq    %rax
    jmp     .Lscalar_col_loop

.Lfirst_done:

    /* ============================================================
     * Second computation: q = A * p
     * ============================================================ */
    xorq    %rax, %rax                  /* row index i = 0 */
    movq    %r14, %rsi                  /* row_ptr = A_base */

.Lrow_loop:
    cmpq    %r13, %rax
    jge     .Lall_done                  /* i >= n ? done */

    vxorpd  %ymm0, %ymm0, %ymm0         /* accumulator = 0 */
    xorq    %r8, %r8                    /* column byte offset = 0 */

.Lvec_col_loop2:
    cmpq    %rcx, %r8
    jg      .Lscalar_col_start2

    vmovupd (%rsi,%r8), %ymm1           /* load 4 elements from row */
    vmovupd (%rbp,%r8), %ymm2           /* load 4 elements from p */
    vmulpd  %ymm2, %ymm1, %ymm1         /* multiply */
    vaddpd  %ymm1, %ymm0, %ymm0         /* accumulate */

    addq    $32, %r8
    jmp     .Lvec_col_loop2

/* ----- horizontal reduction of ymm0 to scalar ----- */
.Lscalar_col_start2:
    vextractf128 $1, %ymm0, %xmm1       /* high 128 bits */
    vaddpd       %xmm1, %xmm0, %xmm0    /* add high to low */
    vhaddpd      %xmm0, %xmm0, %xmm0    /* sum the two doubles */

/* ----- remainder columns (scalar) ----- */
    movq    %r8, %rdx
    shrq    $3, %rdx                    /* column index j = col_offset/8 */

.Lscalar_col_loop2:
    cmpq    %r12, %rdx
    jge     .Lscalar_col_done2

    movsd   (%rsi,%rdx,8), %xmm1        /* A[i*m + j] */
    mulsd   (%rbp,%rdx,8), %xmm1        /* *= p[j] */
    addsd   %xmm1, %xmm0                /* accumulate */

    incq    %rdx
    jmp     .Lscalar_col_loop2

.Lscalar_col_done2:
    vmovsd  %xmm0, (%rbx,%rax,8)        /* q[i] = sum */

    addq    %r11, %rsi                  /* row_ptr += row_stride */
    incq    %rax
    jmp     .Lrow_loop

.Lall_done:
    vzeroupper

    /* ----- epilogue: restore callee-saved registers ----- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size bicg, .-bicg
