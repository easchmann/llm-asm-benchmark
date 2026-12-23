/* 
 * BICG kernel – AVX2 implementation
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 */

.section .text
.balign 32
.globl bicg
.type bicg, @function

bicg:
    /* ------------------------------------------------------------
     * Prologue – load 7th argument (r) and save callee-saved regs
     * ------------------------------------------------------------ */
    movq    8(%rsp), %r10            # R10 = r (7th argument)
    pushq   %rbx                     # save callee-saved registers
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    /* Stack is now 16-byte aligned (5 pushes = 40 bytes, 8+40=48) */

    /* ------------------------------------------------------------
     * Register assignment (preserved across outer loop)
     * ------------------------------------------------------------ */
    movq    %r8,  %rbx               # RBX = q base
    movq    %r9,  %r15               # R15 = p base
    /* RDI = m, RSI = n, RDX = A, RCX = s – keep them */

    /* Pre-compute constants from m (RDI) */
    movq    %rdi, %r12
    salq    $3, %r12                 # R12 = m8 = m * 8 (row stride in bytes)
    movq    %rdi, %r13
    shrq    $2, %r13                 # R13 = m_vec = m / 4 (full 256-bit vectors per row)
    movq    %rdi, %r14
    andq    $3, %r14                 # R14 = m_rem = m % 4 (remainder elements per row)

    /* ------------------------------------------------------------
     * Zero output vector s (length m)
     * ------------------------------------------------------------ */
    vxorpd  %ymm0, %ymm0, %ymm0      # YMM0 = 0.0
    movq    %rcx, %rax               # RAX = s base
    movq    %r13, %r11               # R11 = m_vec
    testq   %r11, %r11
    jz      2f
1:
    vmovupd %ymm0, (%rax)            # store 4 zeros
    addq    $32, %rax
    decq    %r11
    jnz     1b
2:
    movq    %r14, %r11               # R11 = m_rem
    testq   %r11, %r11
    jz      3f
    vxorpd  %xmm1, %xmm1, %xmm1      # XMM1 = 0.0
3:
    vmovsd  %xmm1, (%rax)            # store one zero
    addq    $8, %rax
    decq    %r11
    jnz     3b

    /* ------------------------------------------------------------
     * Outer loop over rows i = 0 .. n-1
     * ------------------------------------------------------------ */
    xorq    %r11, %r11               # i = 0 (outer loop counter)
    movq    %rdx, %rax               # RAX = row_ptr = A base

.outer_loop:
    /* ============ 1) q[i] = dot(A[i,:], p) ============ */
    vxorpd  %ymm1, %ymm1, %ymm1      # clear vector accumulator
    vxorpd  %xmm2, %xmm2, %xmm2      # clear scalar remainder accumulator

    /* Vector part */
    movq    %r11, -8(%rsp)           # save i to red zone
    movq    %r13, %r11               # R11 = m_vec
    movq    %rax, %r8                # R8 = A pointer (row start)
    movq    %r15, %r9                # R9 = p pointer
    testq   %r11, %r11
    jz      .dot_vec_done
.dot_vec_loop:
    vmovupd (%r8), %ymm3             # load 4 doubles from A
    vmovupd (%r9), %ymm4             # load 4 doubles from p
    vmulpd  %ymm4, %ymm3, %ymm3      # multiply
    vaddpd  %ymm3, %ymm1, %ymm1      # accumulate
    addq    $32, %r8
    addq    $32, %r9
    decq    %r11
    jnz     .dot_vec_loop
.dot_vec_done:
    movq    -8(%rsp), %r11           # restore i

    /* Remainder part */
    movq    %r11, -8(%rsp)           # save i
    movq    %r14, %r11               # R11 = m_rem
    testq   %r11, %r11
    jz      .dot_rem_done
.dot_rem_loop:
    vmovsd  (%r8), %xmm3             # load A scalar
    vmovsd  (%r9), %xmm4             # load p scalar
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $8, %r8
    addq    $8, %r9
    decq    %r11
    jnz     .dot_rem_loop
.dot_rem_done:
    movq    -8(%rsp), %r11           # restore i

    /* Horizontal reduction of YMM1 -> XMM1 */
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1      # sum in low 64 bits of XMM1
    vaddsd  %xmm2, %xmm1, %xmm1      # add scalar remainder
    vmovsd  %xmm1, (%rbx, %r11, 8)   # q[i] = result

    /* ============ 2) s[j] += r[i] * A[i][j] for all j ============ */
    vmovsd  (%r10, %r11, 8), %xmm0   # load r[i]
    vbroadcastsd %xmm0, %ymm0        # YMM0 = [r[i], r[i], r[i], r[i]]

    /* Vector part */
    movq    %r11, -8(%rsp)           # save i
    movq    %r13, %r11               # R11 = m_vec
    movq    %rax, %r8                # R8 = A pointer (row start)
    movq    %rcx, %r9                # R9 = s pointer
    testq   %r11, %r11
    jz      .s_vec_done
.s_vec_loop:
    vmovupd (%r8), %ymm1             # load A chunk
    vmulpd  %ymm0, %ymm1, %ymm1      # multiply by r[i]
    vaddpd  (%r9), %ymm1, %ymm1      # add s chunk
    vmovupd %ymm1, (%r9)             # store back to s
    addq    $32, %r8
    addq    $32, %r9
    decq    %r11
    jnz     .s_vec_loop
.s_vec_done:
    movq    -8(%rsp), %r11           # restore i

    /* Remainder part */
    movq    %r11, -8(%rsp)           # save i
    movq    %r14, %r11               # R11 = m_rem
    testq   %r11, %r11
    jz      .s_rem_done
.s_rem_loop:
    vmovsd  (%r8), %xmm1             # load A scalar
    vmulsd  %xmm0, %xmm1, %xmm1      # multiply by r[i] (low 64 bits of XMM0)
    vaddsd  (%r9), %xmm1, %xmm1      # add s scalar
    vmovsd  %xmm1, (%r9)             # store
    addq    $8, %r8
    addq    $8, %r9
    decq    %r11
    jnz     .s_rem_loop
.s_rem_done:
    movq    -8(%rsp), %r11           # restore i

    /* ------------------------------------------------------------
     * Next row
     * ------------------------------------------------------------ */
    incq    %r11                     # i++
    addq    %r12, %rax               # row_ptr += m8
    cmpq    %rsi, %r11               # compare i with n
    jl      .outer_loop

    /* ------------------------------------------------------------
     * Epilogue
     * ------------------------------------------------------------ */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size bicg, .-bicg
