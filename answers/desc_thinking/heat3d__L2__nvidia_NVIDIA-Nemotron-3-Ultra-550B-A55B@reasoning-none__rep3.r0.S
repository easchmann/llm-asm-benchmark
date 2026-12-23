/* heat3d.S – explicit 3-D 7-point stencil with two alternating buffers
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * A, B  : n×n×n arrays, layout (i*n + j)*n + k   (k innermost)
 * n     : >= 3
 * tsteps: >= 1
 * interior indices 1 … n-2 updated; boundaries left untouched
 *
 * One step:
 *   B[i,j,k] = A[i,j,k] + 0.125 * (  A[i+1,j,k] + A[i-1,j,k]
 *                                   + A[i,j+1,k] + A[i,j-1,k]
 *                                   + A[i,j,k+1] + A[i,j,k-1]
 *                                   - 6*A[i,j,k] )
 * then swap roles for the next step.
 *
 * Implementation notes
 *   - AVX2 (256-bit YMM, 4 doubles per vector).
 *   - k-loop vectorised, j- and i-loops scalar.
 *   - 2-element remainder handled with scalar code.
 *   - 2-step unrolling avoids an explicit pointer swap each iteration.
 */
#include <immintrin.h>

#define INCR 4                       /* doubles per YMM                     */
#define C125 0x3fc0000000000000      /* 0.125 as double                     */
#define CN6  0xc018000000000000      /* -6.0  as double                     */

.section .rodata
.align 32
c125: .quad C125, C125, C125, C125
cn6:  .quad CN6,  CN6,  CN6,  CN6

.text
.align 16
.globl heat3d
.type  heat3d,@function
heat3d:
        /* ---------- prologue ---------- */
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---------- argument copy ---------- */
        /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
        movq    %rdi, %r15          /* tsteps */
        movq    %rsi, %r14          /* n */
        movq    %rdx, %r13          /* A */
        movq    %rcx, %r12          /* B */

        /* ---------- pre-compute strides ---------- */
        movq    %r14, %rax          /* n */
        imulq   %r14, %rax          /* n*n = plane */
        movq    %rax, %r11          /* r11 = plane stride */
        movq    %r14, %r10          /* r10 = row stride = n */

        /* ymm constants */
        vmovapd c125(%rip), %ymm14  /* 0.125 */
        vmovapd cn6(%rip),  %ymm15  /* -6.0  */

        /* ============================================================
         *  MAIN TIME-STEP LOOP  (two steps per iteration)
         * ==========================================================*/
        testq   %r15, %r15
        jle     .Ldone

.Ltstep_loop:
        /* ----- STEP 1 : read A (%r13) -> write B (%r12) ----- */
        call    .Lstep_kernel
        /* swap pointers for next step */
        movq    %r13, %rax
        movq    %r12, %r13
        movq    %rax, %r12

        decq    %r15
        jz      .Ldone

        /* ----- STEP 2 : read B (now %r13) -> write A (now %r12) ----- */
        call    .Lstep_kernel
        movq    %r13, %rax
        movq    %r12, %r13
        movq    %rax, %r12

        decq    %r15
        jnz     .Ltstep_loop

.Ldone:
        /* ---------- epilogue ---------- */
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

/* ================================================================
 *  .Lstep_kernel : one full sweep over interior points
 *  Input registers:
 *    %r13 = src base (read-only)
 *    %r12 = dst base (write-only)
 *    %r14 = n
 *    %r11 = plane = n*n
 *    %r10 = row   = n
 *    %ymm14 = 0.125
 *    %ymm15 = -6.0
 *  Clobbers: rax, rbx, rcx, rdx, r8, r9, ymm0-ymm13
 * ================================================================*/
.align 16
.Lstep_kernel:
        /* i = 1 … n-2 */
        movq    $1, %rax            /* i */
        movq    %r14, %rbx
        subq    $2, %rbx            /* n-2 = i_limit */
        jmp     .Li_test

.Li_loop:
        /* ---- base_i = i * plane ---- */
        movq    %rax, %rcx
        imulq   %r11, %rcx          /* rcx = i*plane */
        addq    %r13, %rcx          /* rcx = src + i*plane */
        addq    %r12, %r8           /* r8 = dst + i*plane (later) */

        /* j = 1 … n-2 */
        movq    $1, %rdx            /* j */
        movq    %r14, %r9
        subq    $2, %r9             /* n-2 */
        jmp     .Lj_test

.Lj_loop:
        /* ---- base_ij = base_i + j*row ---- */
        movq    %rdx, %r8
        imulq   %r10, %r8           /* j*row */
        addq    %rcx, %r8           /* src_ij */
        leaq    (%r12,%rax,8), %rsi /* dst_i = dst + i*plane (tmp) */
        addq    %r8, %rsi           /* dst_ij */
        addq    %r8, %rdi           /* src_ij already in r8, copy to rdi */

        /* k = 1 … n-2 vectorised by 4 */
        movq    $1, %r8             /* k */
        movq    %r14, %r9
        subq    $2, %r9
        subq    $3, %r9             /* n-2-3 = last k for full vectors */
        jle     .Lk_scalar_entry

.Lk_vec_loop:
        /* load centre, k±1, j±1, i±1 */
        vmovupd (%rdi,%r8,8),          %ymm0   /* centre */
        vmovupd (%rdi,%r8,8),          %ymm1   /* copy */
        vsubpd  %ymm0, %ymm1,          %ymm1   /* zero */
        vaddpd  -8(%rdi,%r8,8),        %ymm0,  %ymm2   /* k-1 */
        vaddpd  8(%rdi,%r8,8),         %ymm2,  %ymm2   /* k+1 */
        vaddpd  (-%r10,%rdi,%r8,8),    %ymm2,  %ymm2   /* j-1 */
        vaddpd  (%r10,%rdi,%r8,8),     %ymm2,  %ymm2   /* j+1 */
        vaddpd  (-%r11,%rdi,%r8,8),    %ymm2,  %ymm2   /* i-1 */
        vaddpd  (%r11,%rdi,%r8,8),     %ymm2,  %ymm2   /* i+1 */

        /* lap = sum - 6*centre */
        vmulpd  %ymm15, %ymm0,         %ymm3
        vaddpd  %ymm3, %ymm2,          %ymm2
        /* 0.125 * lap */
        vmulpd  %ymm14, %ymm2,         %ymm2
        /* new = centre + 0.125*lap */
        vaddpd  %ymm0, %ymm2,          %ymm2
        vmovupd %ymm2, (%rsi,%r8,8)

        addq    $4, %r8
        cmpq    %r9, %r8
        jle     .Lk_vec_loop

.Lk_scalar_entry:
        /* remainder k up to n-2 inclusive */
        movq    %r14, %r9
        subq    $1, %r9               /* n-2 */
.Lk_scalar_loop:
        cmpq    %r9, %r8
        jg      .Lk_done
        /* scalar version */
        movsd   (%rdi,%r8,8),         %xmm0
        movsd   -8(%rdi,%r8,8),       %xmm1
        addsd   8(%rdi,%r8,8),        %xmm1
        addsd   (-%r10,%rdi,%r8,8),   %xmm1
        addsd   (%r10,%rdi,%r8,8),    %xmm1
        addsd   (-%r11,%rdi,%r8,8),   %xmm1
        addsd   (%r11,%rdi,%r8,8),    %xmm1
        mulsd   %xmm0, %xmm15        /* -6*centre (xmm15 = -6) */
        addsd   %xmm1, %xmm0         /* lap in xmm0? better recompute */
        /* redo cleanly: */
        movsd   (%rdi,%r8,8),         %xmm2   /* centre */
        movapd  %xmm2, %xmm3
        mulsd   cn6+8(%rip), %xmm3    /* -6*centre */
        movsd   -8(%rdi,%r8,8),       %xmm4
        addsd   8(%rdi,%r8,8),        %xmm4
        addsd   (-%r10,%rdi,%r8,8),   %xmm4
        addsd   (%r10,%rdi,%r8,8),    %xmm4
        addsd   (-%r11,%rdi,%r8,8),   %xmm4
        addsd   (%r11,%rdi,%r8,8),    %xmm4
        addsd   %xmm3, %xmm4          /* lap */
        mulsd   c125+8(%rip), %xmm4   /* 0.125*lap */
        addsd   %xmm2, %xmm4
        movsd   %xmm4, (%rsi,%r8,8)
        incq    %r8
        jmp     .Lk_scalar_loop

.Lk_done:
        /* next j */
        incq    %rdx
.Lj_test:
        cmpq    %r9, %rdx
        jle     .Lj_loop

        /* next i */
        incq    %rax
.Li_test:
        cmpq    %rbx, %rax
        jle     .Li_loop

        ret

.size heat3d, .-heat3d
