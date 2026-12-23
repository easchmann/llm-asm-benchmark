/* void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * Computes y = A^T (A x).
 *   tmp[i] = sum_j A[i*n+j] * x[j]          (i = 0..m-1)
 *   y[j]   = sum_i A[i*n+j] * tmp[i]        (j = 0..n-1)
 *
 * Arguments (System V AMD64):
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Uses AVX (VEX-encoded 256-bit ops, no FMA, no AVX-512).
 * Makes no calls. Only r12 is callee-saved and is preserved.
 */

        .text
        .globl  atax
        .type   atax, @function

atax:
        push    %r12
        mov     %rsi, %r12
        and     $-4, %r12               # r12 = n & ~3 (vector-covered prefix)

        /* ---------- Phase 1: tmp = A x ---------- */
        xor     %r10, %r10              # i = 0
.Lp1_row:
        cmp     %rdi, %r10
        jge     .Lp1_done
        mov     %r10, %rax
        imul    %rsi, %rax              # i*n
        lea     (%rdx,%rax,8), %r11     # r11 = &A[i*n]
        vxorpd  %ymm0, %ymm0, %ymm0     # 4-wide accumulator
        xor     %eax, %eax              # j = 0
.Lp1_vec:
        cmp     %r12, %rax
        jge     .Lp1_vec_done
        vmovupd (%r11,%rax,8), %ymm1
        vmulpd  (%rcx,%rax,8), %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        add     $4, %rax
        jmp     .Lp1_vec
.Lp1_vec_done:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0     # xmm0[0] = horizontal sum
        cmp     %rsi, %rax
        jge     .Lp1_store
.Lp1_tail:
        vmovsd  (%r11,%rax,8), %xmm1
        vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        inc     %rax
        cmp     %rsi, %rax
        jl      .Lp1_tail
.Lp1_store:
        vmovsd  %xmm0, (%r9,%r10,8)     # tmp[i] = dot
        inc     %r10
        jmp     .Lp1_row
.Lp1_done:

        /* ---------- Phase 2: y = A^T tmp ---------- */
        /* Zero y[0..n-1] */
        vxorpd  %ymm0, %ymm0, %ymm0
        xor     %eax, %eax
.Lz_vec:
        cmp     %r12, %rax
        jge     .Lz_vec_done
        vmovupd %ymm0, (%r8,%rax,8)
        add     $4, %rax
        jmp     .Lz_vec
.Lz_vec_done:
        cmp     %rsi, %rax
        jge     .Lz_done
.Lz_tail:
        vmovsd  %xmm0, (%r8,%rax,8)
        inc     %rax
        cmp     %rsi, %rax
        jl      .Lz_tail
.Lz_done:

        /* Accumulate: y[j] += A[i*n+j] * tmp[i] for each row i */
        xor     %r10, %r10              # i = 0
.Lp2_row:
        cmp     %rdi, %r10
        jge     .Lp2_done
        mov     %r10, %rax
        imul    %rsi, %rax
        lea     (%rdx,%rax,8), %r11     # r11 = &A[i*n]
        vbroadcastsd (%r9,%r10,8), %ymm3   # ymm3 = broadcast tmp[i] (low lane = scalar)
        xor     %eax, %eax
.Lp2_vec:
        cmp     %r12, %rax
        jge     .Lp2_vec_done
        vmovupd (%r11,%rax,8), %ymm1
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  (%r8,%rax,8), %ymm1, %ymm1
        vmovupd %ymm1, (%r8,%rax,8)
        add     $4, %rax
        jmp     .Lp2_vec
.Lp2_vec_done:
        cmp     %rsi, %rax
        jge     .Lp2_next
.Lp2_tail:
        vmovsd  (%r11,%rax,8), %xmm1
        vmulsd  %xmm3, %xmm1, %xmm1
        vaddsd  (%r8,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%r8,%rax,8)
        inc     %rax
        cmp     %rsi, %rax
        jl      .Lp2_tail
.Lp2_next:
        inc     %r10
        jmp     .Lp2_row
.Lp2_done:

        vzeroupper
        pop     %r12
        ret

        .size   atax, .-atax

        .section .note.GNU-stack,"",@progbits
