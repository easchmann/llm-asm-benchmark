#include <linux/unistd.h>

/* 
 * void bicg(long m, long n, const double *A, double *s, double *q, 
 *           const double *p, const double *r)
 *
 * System V AMD64 calling convention:
 *   RDI = m, RSI = n, RDX = A, RCX = s, R8 = q, R9 = p
 *   7th argument (r) on stack at 8(%rsp) at function entry.
 *
 * Uses AVX2 (YMM registers, 4 doubles per vector).
 * Caller-saved vector registers: YMM0-YMM5 (XMM0-XMM5).
 * Callee-saved GPRs used: R12, R13, R14 (saved/restored).
 */
.section .text
.align 16
.globl bicg
.type bicg, @function
bicg:
    /* Load 7th argument (r) before pushing callee-saved registers */
    movq    8(%rsp), %r10          # r = 7th argument

    /* Save callee-saved registers we will modify */
    pushq   %r12
    pushq   %r13
    pushq   %r14

    /* Register assignment after prologue:
     *   RDI = m, RSI = n, RDX = A, RCX = s, R8 = q, R9 = p, R10 = r
     *   R11 = outer loop index i
     *   R12 = m8 = m * 8 (byte stride of a row)
     *   R13 = row_ptr (current row of A)
     *   R14 = inner loop index j
     *   RAX = temporary
     */
    leaq    (%rdi,%rdi,2), %r12    # R12 = m * 3? Wait, need m*8. Use leaq (,%rdi,8)
    leaq    (,%rdi,8), %r12        # R12 = m * 8
    movq    %rdx, %r13             # row_ptr = A
    xorq    %r11, %r11             # i = 0

    /* Zero the s array (length m) */
    vxorpd  %ymm0, %ymm0, %ymm0    # YMM0 = 0.0 (4 doubles)
    movq    %rdi, %rax
    andq    $-4, %rax              # largest multiple of 4 <= m
    xorq    %r14, %r14             # j = 0
.L_zero_vec:
    cmpq    %rax, %r14
    jge     .L_zero_vec_done
    vmovupd %ymm0, (%rcx,%r14,8)   # store 4 zeros to s[j]
    addq    $4, %r14
    jmp     .L_zero_vec
.L_zero_vec_done:
    cmpq    %rdi, %r14
    jge     .L_zero_done
.L_zero_scalar:
    vmovsd  %xmm0, (%rcx,%r14,8)   # store scalar zero
    incq    %r14
    cmpq    %rdi, %r14
    jl      .L_zero_scalar
.L_zero_done:

    /* Outer loop over rows i = 0 .. n-1 */
.L_outer_loop:
    cmpq    %rsi, %r11
    jge     .L_outer_done

    /* Load r_i = r[i] and broadcast to YMM4 */
    vmovsd  (%r10,%r11,8), %xmm4   # XMM4 = r_i (low 64 bits)
    vbroadcastsd %xmm4, %ymm4      # YMM4 = [r_i, r_i, r_i, r_i]

    /* Zero vector accumulator for q_i (YMM0) */
    vxorpd  %ymm0, %ymm0, %ymm0

    /* Inner vector loop: j = 0 .. m-4 step 4 */
    xorq    %r14, %r14             # j = 0
    movq    %rdi, %rax
    andq    $-4, %rax              # vector loop limit
.L_inner_vec:
    cmpq    %rax, %r14
    jge     .L_inner_vec_done

    /* Load A[i*m + j : j+4] */
    vmovupd (%r13,%r14,8), %ymm1   # YMM1 = A_vec
    /* Load p[j : j+4] */
    vmovupd (%r9,%r14,8), %ymm2    # YMM2 = p_vec

    /* q_i += A_vec * p_vec */
    vmulpd  %ymm2, %ymm1, %ymm3    # YMM3 = A_vec * p_vec
    vaddpd  %ymm3, %ymm0, %ymm0    # accumulate in YMM0

    /* s[j : j+4] += r_i * A_vec */
    vmulpd  %ymm4, %ymm1, %ymm3    # YMM3 = r_i * A_vec (reuse YMM3)
    vmovupd (%rcx,%r14,8), %ymm5   # YMM5 = s_vec
    vaddpd  %ymm3, %ymm5, %ymm5    # YMM5 += r_i * A_vec
    vmovupd %ymm5, (%rcx,%r14,8)   # store back to s

    addq    $4, %r14
    jmp     .L_inner_vec
.L_inner_vec_done:

    /* Horizontal sum of YMM0 -> scalar in XMM0 */
    vextractf128 $1, %ymm0, %xmm1  # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0    # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0    # hadd: xmm0[0] += xmm0[1]
    /* Now XMM0 holds q_i (low 64 bits). Keep in XMM0 for remainder loop. */

    /* Remainder loop for inner (j from r14 to m-1) */
    cmpq    %rdi, %r14
    jge     .L_inner_done
.L_inner_scalar:
    /* Load A[j] and p[j] */
    vmovsd  (%r13,%r14,8), %xmm1   # XMM1 = A_j
    vmovsd  (%r9,%r14,8), %xmm2    # XMM2 = p_j
    /* q_i += A_j * p_j */
    vmulsd  %xmm2, %xmm1, %xmm3    # XMM3 = A_j * p_j
    vaddsd  %xmm3, %xmm0, %xmm0    # accumulate q_i in XMM0

    /* s[j] += r_i * A_j */
    vmovsd  (%rcx,%r14,8), %xmm5   # XMM5 = s_j
    vmulsd  %xmm4, %xmm1, %xmm3    # XMM3 = r_i * A_j (XMM4 holds r_i)
    vaddsd  %xmm3, %xmm5, %xmm5    # s_j += r_i * A_j
    vmovsd  %xmm5, (%rcx,%r14,8)   # store s_j

    incq    %r14
    cmpq    %rdi, %r14
    jl      .L_inner_scalar
.L_inner_done:

    /* Store q_i to q[i] */
    vmovsd  %xmm0, (%r8,%r11,8)

    /* Advance to next row */
    addq    %r12, %r13             # row_ptr += m*8
    incq    %r11                   # i++
    jmp     .L_outer_loop
.L_outer_done:

    /* Restore callee-saved registers and return */
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size bicg, .-bicg
