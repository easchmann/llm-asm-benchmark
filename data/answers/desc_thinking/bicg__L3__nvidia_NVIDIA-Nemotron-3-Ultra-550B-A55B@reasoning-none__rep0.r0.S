#include <linux/version.h>
#include <linux/types.h>
#include <linux/errno.h>
#include <asm/unistd.h>
#include <asm/hwcap.h>
#include <asm/cpufeature.h>

/*
 * x86-64 assembly implementation of the BiCG kernel:
 *
 * void bicg(long m, long n,
 *           const double *A,
 *           double *s, double *q,
 *           const double *p, const double *r)
 *
 * Computes:
 *   s = A^T * r   (size m)
 *   q = A * p     (size n)
 *
 * A is n x m row-major.  System V AMD64 ABI.
 * SSE2 / AVX / AVX2 only, no AVX-512, no library calls.
 */

.file   "bicg.S"
.text
.balign 32
.globl  bicg
.type   bicg,@function

/* -------------------------------------------------------------
 * Register map on entry (System V AMD64 ABI):
 *   RDI = m        (columns of A, length of s / p)
 *   RSI = n        (rows    of A, length of q / r)
 *   RDX = A        (const double *, n*m elements, row-major)
 *   RCX = s        (double *,       m elements, output)
 *   R8  = q        (double *,       n elements, output)
 *   R9  = p        (const double *, m elements)
 *   [RSP+8] = r    (const double *, n elements)
 * ------------------------------------------------------------ */
bicg:
        /* ---- prologue: save callee-saved regs we will clobber ---- */
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---- copy arguments to stable registers ---- */
        movq    %rdi, %r15        /* r15 = m */
        movq    %rsi, %r14        /* r14 = n */
        movq    %rdx, %r13        /* r13 = A */
        movq    %rcx, %r12        /* r12 = s */
        movq    %r8,  %rbx        /* rbx = q */
        movq    %r9,  %rbp        /* rbp = p */
        movq    48(%rsp), %r11    /* r11 = r  (6 pushes *8 = 48, +8 ret addr = 56, but RSP already moved by pushes? 
                                     Actually after 6 pushes, RSP = original_RSP - 48. The 7th arg is at original_RSP+8*6? 
                                     Let's re-evaluate: 
                                     Entry RSP points to return addr.
                                     push rbp -> RSP-8
                                     push rbx -> RSP-16
                                     push r12 -> RSP-24
                                     push r13 -> RSP-32
                                     push r14 -> RSP-40
                                     push r15 -> RSP-48
                                     7th arg (r) is at entry RSP + 8*6 = entry RSP + 48.
                                     Current RSP = entry RSP - 48.
                                     So 7th arg is at current RSP + 96.
                                     Wait, standard ABI: args 1-6 in regs, 7th on stack at [RSP+8] at function entry.
                                     After pushing 6 regs (48 bytes), RSP = entry_RSP - 48.
                                     The 7th arg is at entry_RSP + 8*6 = entry_RSP + 48.
                                     So offset from current RSP = (entry_RSP + 48) - (entry_RSP - 48) = 96.
                                   */
        /* Correction: 6 pushes = 48 bytes. 7th arg at entry_RSP+48. Current RSP = entry_RSP-48. Offset = 96. */
        movq    96(%rsp), %r11    /* r11 = r */

        /* ---------------------------------------------------------
         * Phase 1: q = A * p   (size n)
         * A is n x m row-major.  We zero q, then for each column j
         * add p[j] * A[*,j] to q.
         * -------------------------------------------------------- */
        /* zero q[0..n-1] */
        xorl    %eax, %eax
        vxorpd  %ymm0, %ymm0, %ymm0
        testq   %r14, %r14
        jz      .L_q_done
        movq    %r14, %rcx        /* rcx = n */
        movq    %rbx, %rdi        /* rdi = q */
.L_q_zero_vec:
        cmpq    $4, %rcx
        jb      .L_q_zero_scalar
        vmovapd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rcx
        jmp     .L_q_zero_vec
.L_q_zero_scalar:
        testq   %rcx, %rcx
        jz      .L_q_done
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rcx
        jmp     .L_q_zero_scalar
.L_q_done:

        /* accumulate q += A * p */
        testq   %r15, %r15        /* m == 0 ? */
        jz      .L_q_accum_done
        movq    %r15, %rcx        /* rcx = m */
        movq    %rbp, %rsi        /* rsi = p */
        movq    %r13, %rdi        /* rdi = A */
        movq    %rbx, %rdx        /* rdx = q (accumulator base) */
.L_q_outer:
        /* load p[j] and broadcast */
        vmovsd  (%rsi), %xmm1
        vbroadcastsd %xmm1, %ymm1
        /* inner loop over rows (n) */
        movq    %r14, %r8         /* r8 = n */
        movq    %rdi, %r9         /* r9 = A row start */
        movq    %rdx, %r10        /* r10 = q */
.L_q_inner_vec:
        cmpq    $4, %r8
        jb      .L_q_inner_scalar
        vmovapd (%r9), %ymm2
        vfmadd231pd %ymm1, %ymm2, %ymm3   /* ymm3 = ymm1*ymm2 + ymm3? No, FMA3: Fmadd231 a,b,c -> a*b+c. 
                                             We want q += p[j]*A. So load q, fma, store.
                                             Or keep q in register? q is large.
                                             Better: load q, fma, store.
                                             vmovapd (%r10), %ymm3
                                             vfmadd231pd %ymm1, %ymm2, %ymm3
                                             vmovapd %ymm3, (%r10)
                                           */
        /* Let's do load q, fma, store */
        vmovapd (%r10), %ymm3
        vfmadd231pd %ymm1, %ymm2, %ymm3
        vmovapd %ymm3, (%r10)
        addq    $32, %r9
        addq    $32, %r10
        subq    $4, %r8
        jmp     .L_q_inner_vec
.L_q_inner_scalar:
        testq   %r8, %r8
        jz      .L_q_next_col
        vmovsd  (%r9), %xmm2
        vmovsd  (%r10), %xmm3
        vfmadd231sd %xmm1, %xmm2, %xmm3
        vmovsd  %xmm3, (%r10)
        addq    $8, %r9
        addq    $8, %r10
        decq    %r8
        jmp     .L_q_inner_scalar
.L_q_next_col:
        addq    $8, %rsi          /* p++ */
        addq    %r14, %rdi        /* A += n (next column start? Wait. A is row major. A[i*m+j].
                                     Outer loop j (columns). Inner loop i (rows).
                                     For fixed j, elements are A[i*m+j] for i=0..n-1. Stride = m*sizeof(double).
                                     My inner loop r9 walks A[i*m+j] with stride m*8.
                                     But I used addq $32, %r9 (contiguous). That's WRONG for row-major column access.
                                     Row major: row i elements contiguous. Column j elements strided by m.
                                     So for q = A*p: q_i = sum_j A_ij * p_j.
                                     Outer loop i (rows) is better for memory locality! 
                                     Let's rethink.
                                     q = A * p. q size n. A is n x m.
                                     For each row i: q[i] = dot(A[i,:], p).
                                     This is contiguous access on A and p.
                                     Much better.
                                     Similarly s = A^T * r. s size m. s[j] = sum_i A[i,j] * r[i].
                                     This is strided access on A (column), contiguous on r.
                                     Or outer loop i: s += r[i] * A[i,:]. Contiguous on A row, contiguous on s.
                                     This is better for both.
                                     Let's redo both phases with row-wise outer loop.
                                   */
        /* Scratch the column-wise approach. Restart logic. */
        jmp .L_restart_logic

/* -------------------------------------------------------------
 * RESTART: Row-wise outer loops for both computations.
 * ------------------------------------------------------------ */
.L_restart_logic:
        /* Registers saved:
           r15=m, r14=n, r13=A, r12=s, rbx=q, rbp=p, r11=r
           Callee saved: rbp, rbx, r12-r15 saved on stack.
        */

        /* ---------- Phase 1: q = A * p (row-wise) ---------- */
        /* Zero q */
        xorl    %eax, %eax
        vxorpd  %ymm0, %ymm0, %ymm0
        testq   %r14, %r14
        jz      .L_q_done2
        movq    %r14, %rcx
        movq    %rbx, %rdi
.L_q_zero_vec2:
        cmpq    $4, %rcx
        jb      .L_q_zero_scalar2
        vmovapd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rcx
        jmp     .L_q_zero_vec2
.L_q_zero_scalar2:
        testq   %rcx, %rcx
        jz      .L_q_done2
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rcx
        jmp     .L_q_zero_scalar2
.L_q_done2:

        /* q_i = sum_j A[i*m+j] * p[j] */
        testq   %r14, %r14
        jz      .L_phase1_done
        movq    %r14, %rcx        /* rcx = n (rows) */
        movq    %r13, %rsi        /* rsi = A (row 0) */
        movq    %rbx, %rdi        /* rdi = q */
        movq    %rbp, %r8         /* r8 = p (base) */
        movq    %r15, %r9         /* r9 = m */
.L_q_row_loop:
        /* Process one row: dot product of A[row] (len m) and p (len m) */
        /* Accumulate in ymm1 (4 doubles) */
        vxorpd  %ymm1, %ymm1, %ymm1
        testq   %r9, %r9
        jz      .L_q_row_store
        movq    %r9, %r10         /* r10 = m */
        movq    %rsi, %r11        /* r11 = A row pointer */
        movq    %r8, %rdx         /* rdx = p pointer */
.L_q_dot_vec:
        cmpq    $4, %r10
        jb      .L_q_dot_scalar
        vmovapd (%r11), %ymm2     /* A */
        vmovapd (%rdx), %ymm3     /* p */
        vfmadd231pd %ymm2, %ymm3, %ymm1  /* ymm1 += ymm2 * ymm3 */
        addq    $32, %r11
        addq    $32, %rdx
        subq    $4, %r10
        jmp     .L_q_dot_vec
.L_q_dot_scalar:
        testq   %r10, %r10
        jz      .L_q_row_hadd
        vmovsd  (%r11), %xmm2
        vmovsd  (%rdx), %xmm3
        vfmadd231sd %xmm2, %xmm3, %xmm1  /* xmm1[0] += ... */
        addq    $8, %r11
        addq    $8, %rdx
        decq    %r10
        jmp     .L_q_dot_scalar
.L_q_row_hadd:
        /* Horizontal sum of ymm1 (4 doubles) -> scalar */
        /* ymm1 = [a3, a2, a1, a0] (high to low in 128-bit lanes? 
           AVX: vhaddpd adds pairs within 128-bit lanes.
           vextractf128 $1, %ymm1, %xmm2  ; high lane
           vaddpd %xmm1, %xmm2, %xmm1     ; add low and high lanes -> [a1+a3, a0+a2]
           vhaddpd %xmm1, %xmm1, %xmm1    ; [a0+a2+a1+a3, a0+a2+a1+a3]
           vmovsd %xmm1, (%rdi)
        */
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm1, %xmm2, %xmm1
        vhaddpd %xmm1, %xmm1, %xmm1
        vmovsd  %xmm1, (%rdi)
        /* Next row */
        addq    $8, %rdi          /* q++ */
        addq    %r15, %rsi        /* A += m (next row) */
        decq    %rcx
        jnz     .L_q_row_loop
.L_phase1_done:

        /* ---------- Phase 2: s = A^T * r (row-wise accumulation) ---------- */
        /* s_j = sum_i A[i*m+j] * r[i] */
        /* Zero s (size m) */
        vxorpd  %ymm0, %ymm0, %ymm0
        testq   %r15, %r15
        jz      .L_s_done
        movq    %r15, %rcx
        movq    %r12, %rdi
.L_s_zero_vec:
        cmpq    $4, %rcx
        jb      .L_s_zero_scalar
        vmovapd %ymm0, (%rdi)
        addq    $32, %rdi
        subq    $4, %rcx
        jmp     .L_s_zero_vec
.L_s_zero_scalar:
        testq   %rcx, %rcx
        jz      .L_s_done
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rcx
        jmp     .L_s_zero_scalar
.L_s_done:

        /* Accumulate s += r[i] * A[i,:] for each row i */
        testq   %r14, %r14
        jz      .L_all_done
        movq    %r14, %rcx        /* rcx = n */
        movq    %r13, %rsi        /* rsi = A row 0 */
        movq    %r11, %rdi        /* rdi = r */
        movq    %r12, %r8         /* r8 = s (base) */
        movq    %r15, %r9         /* r9 = m */
.L_s_row_loop:
        /* Load r[i] and broadcast */
        vmovsd  (%rdi), %xmm1
        vbroadcastsd %xmm1, %ymm1
        /* s[0..m-1] += r[i] * A[i, 0..m-1] */
        testq   %r9, %r9
        jz      .L_s_next_row
        movq    %r9, %r10         /* r10 = m */
        movq    %rsi, %r11        /* r11 = A row */
        movq    %r8, %rdx         /* rdx = s */
.L_s_accum_vec:
        cmpq    $4, %r10
        jb      .L_s_accum_scalar
        vmovapd (%rdx), %ymm2     /* load s */
        vmovapd (%r11), %ymm3     /* load A row */
        vfmadd231pd %ymm1, %ymm3, %ymm2  /* ymm2 = ymm1*ymm3 + ymm2 */
        vmovapd %ymm2, (%rdx)     /* store s */
        addq    $32, %r11
        addq    $32, %rdx
        subq    $4, %r10
        jmp     .L_s_accum_vec
.L_s_accum_scalar:
        testq   %r10, %r10
        jz      .L_s_next_row
        vmovsd  (%rdx), %xmm2
        vmovsd  (%r11), %xmm3
        vfmadd231sd %xmm1, %xmm3, %xmm2
        vmovsd  %xmm2, (%rdx)
        addq    $8, %r11
        addq    $8, %rdx
        decq    %r10
        jmp     .L_s_accum_scalar
.L_s_next_row:
        addq    $8, %rdi          /* r++ */
        addq    %r15, %rsi        /* A += m (next row) */
        decq    %rcx
        jnz     .L_s_row_loop

.L_all_done:
        /* ---- epilogue ---- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

.size   bicg, .-bicg
.section .note.GNU-stack,"",@progbits
