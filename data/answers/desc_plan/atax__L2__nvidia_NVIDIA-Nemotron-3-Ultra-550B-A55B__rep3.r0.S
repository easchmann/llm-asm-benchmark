/* atax.S -- compute y = A^T (A x) for m x n matrix A, vectors x, y (len n), tmp (len m) */
/* GNU assembler, AT&T syntax, x86-64 Linux, System V ABI */
/* Uses AVX2 (YMM registers). No AVX-512. */

#include <stddef.h>   /* for offsetof etc. if needed, not strictly required */

.text
.global atax
.type   atax, @function
.align  32

atax:
        /* ---------- Prologue: save callee-saved registers ---------- */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---------- Argument copy to callee-saved registers ---------- */
        /* RDI=m, RSI=n, RDX=A, RCX=x, R8=y, R9=tmp */
        movq    %rdi, %rbx          /* RBX = m */
        movq    %rsi, %r12          /* R12 = n */
        movq    %rdx, %r13          /* R13 = A (base) */
        movq    %rcx, %r14          /* R14 = x (base) */
        movq    %r8,  %r15          /* R15 = y (base) */
        movq    %r9,  %rbp          /* RBP = tmp (base) */

        /* ---------- Pre-compute constants ---------- */
        leaq    (,%r12,8), %r11     /* R11 = stride_A = n * 8 (bytes per row) */
        movq    %r12, %r10
        andq    $-4, %r10           /* R10 = n_vec = largest multiple of 4 <= n */

        /* ============================================================
         * Step 1: tmp = A * x   (tmp length m)
         * ============================================================ */
        xorq    %rax, %rax          /* row index i = 0 */
        movq    %r13, %rsi          /* RSI = row_ptr = A */
        movq    %rbp, %rdi          /* RDI = tmp_ptr = tmp */

.L_row_loop1:
        cmpq    %rbx, %rax
        jge     .L_step1_done

        vxorpd  %ymm0, %ymm0, %ymm0         /* YMM0 = accumulator = 0 */
        xorq    %rcx, %rcx                  /* column index j = 0 */

        /* ---- Vectorised inner loop (4 doubles per iteration) ---- */
.L_inner_vec1:
        cmpq    %r10, %rcx
        jge     .L_inner_rem1

        vmovupd (%rsi,%rcx,8), %ymm1        /* load A[i, j:j+4] */
        vmovupd (%r14,%rcx,8), %ymm2        /* load x[j:j+4] */
        vmulpd  %ymm2, %ymm1, %ymm1         /* A * x */
        vaddpd  %ymm1, %ymm0, %ymm0         /* accumulate */
        addq    $4, %rcx
        jmp     .L_inner_vec1

        /* ---- Horizontal reduction of YMM0 -> XMM0 (scalar sum) ---- */
.L_inner_rem1:
        vextractf128 $1, %ymm0, %xmm1       /* high 128 bits */
        vaddpd  %xmm1, %xmm0, %xmm0         /* add low + high */
        vhaddpd %xmm0, %xmm0, %xmm0         /* hadd -> both lanes = total sum */

        /* ---- Remainder loop (scalar, 1..3 elements) ---- */
.L_rem_loop1:
        cmpq    %r12, %rcx
        jge     .L_rem_done1

        vmovsd  (%rsi,%rcx,8), %xmm1        /* A[i, j] */
        vmovsd  (%r14,%rcx,8), %xmm2        /* x[j] */
        vmulsd  %xmm2, %xmm1, %xmm1         /* A * x */
        vaddsd  %xmm1, %xmm0, %xmm0         /* accumulate into low 64 bits of XMM0 */
        incq    %rcx
        jmp     .L_rem_loop1

.L_rem_done1:
        vmovsd  %xmm0, (%rdi)               /* store tmp[i] */

        /* ---- Next row ---- */
        addq    %r11, %rsi                  /* row_ptr += stride_A */
        addq    $8, %rdi                    /* tmp_ptr += 8 */
        incq    %rax
        jmp     .L_row_loop1

.L_step1_done:

        /* ============================================================
         * Step 2: Initialise y = 0  (length n)
         * ============================================================ */
        vxorpd  %ymm0, %ymm0, %ymm0         /* YMM0 = 0 */
        xorq    %rcx, %rcx                  /* j = 0 */

.L_zero_vec:
        cmpq    %r10, %rcx
        jge     .L_zero_rem

        vmovupd %ymm0, (%r15,%rcx,8)        /* store 4 zeros to y */
        addq    $4, %rcx
        jmp     .L_zero_vec

.L_zero_rem:
        vxorpd  %xmm0, %xmm0, %xmm0         /* XMM0 = 0 */
        cmpq    %r12, %rcx
        jge     .L_zero_done

        vmovsd  %xmm0, (%r15,%rcx,8)        /* store scalar zero */
        incq    %rcx
        jmp     .L_zero_rem

.L_zero_done:

        /* ============================================================
         * Step 3: y += tmp[i] * A[i,:]   (rank-1 updates)
         * ============================================================ */
        xorq    %rax, %rax                  /* i = 0 */
        movq    %r13, %rsi                  /* RSI = row_ptr = A */
        movq    %rbp, %rdi                  /* RDI = tmp_ptr = tmp */

.L_outer3:
        cmpq    %rbx, %rax
        jge     .L_step3_done

        /* Broadcast tmp[i] to all lanes of YMM0 */
        vmovsd  (%rdi), %xmm0
        vbroadcastsd %xmm0, %ymm0           /* YMM0 = {tmp[i], tmp[i], tmp[i], tmp[i]} */

        xorq    %rcx, %rcx                  /* j = 0 */

        /* ---- Vectorised inner loop (4 doubles) ---- */
.L_inner_vec3:
        cmpq    %r10, %rcx
        jge     .L_inner_rem3

        vmovupd (%rsi,%rcx,8), %ymm1        /* load A[i, j:j+4] */
        vmovupd (%r15,%rcx,8), %ymm2        /* load y[j:j+4] */
        vmulpd  %ymm0, %ymm1, %ymm1         /* tmp[i] * A */
        vaddpd  %ymm1, %ymm2, %ymm2         /* y += */
        vmovupd %ymm2, (%r15,%rcx,8)        /* store y */
        addq    $4, %rcx
        jmp     .L_inner_vec3

        /* ---- Remainder loop (scalar) ---- */
.L_inner_rem3:
        cmpq    %r12, %rcx
        jge     .L_rem_done3

        vmovsd  (%rsi,%rcx,8), %xmm1        /* A[i, j] */
        vmovsd  (%r15,%rcx,8), %xmm2        /* y[j] */
        vmulsd  %xmm0, %xmm1, %xmm1         /* tmp[i] * A (XMM0 holds broadcast value) */
        vaddsd  %xmm1, %xmm2, %xmm2         /* y += */
        vmovsd  %xmm2, (%r15,%rcx,8)        /* store y[j] */
        incq    %rcx
        jmp     .L_inner_rem3

.L_rem_done3:
        addq    %r11, %rsi                  /* row_ptr += stride_A */
        addq    $8, %rdi                    /* tmp_ptr += 8 */
        incq    %rax
        jmp     .L_outer3

.L_step3_done:

        /* ---------- Epilogue: restore callee-saved registers ---------- */
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

.size   atax, .-atax
