#include <sys/asm.h>

.text
.globl bicg
.type bicg, @function
bicg:
    /* ------------------------------------------------------------
     * Prologue: grab 7th argument (r) before we touch the stack,
     * then save all callee‑saved registers we will use.
     * ---------------------------------------------------------- */
    movq    8(%rsp), %r10           # r = 7th argument (caller‑saved, keep in r10)

    pushq   %rbx                    # save callee‑saved registers
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * Register assignment (matches the plan):
     *   r12 = m,  r13 = n,  r14 = A,  r15 = s,
     *   rbx = q,  rbp = p,  r10 = r (already loaded)
     * ---------------------------------------------------------- */
    movq    %rdi, %r12              # m
    movq    %rsi, %r13              # n
    movq    %rdx, %r14              # A
    movq    %rcx, %r15              # s
    movq    %r8,  %rbx              # q  (save q in rbx, free r8)
    movq    %r9,  %rbp              # p

    /* ------------------------------------------------------------
     * Pre‑compute constants:
     *   r11 = row stride in bytes = m * 8
     *   r8  = vector loop limit = m & ~3  (largest multiple of 4 ≤ m)
     * ---------------------------------------------------------- */
    leaq    (%r12,%r12,4), %r11     # r11 = m * 5?  Wait: m*8 = m<<3.
    # Correction: leaq (%r12,%r12,4) = 5*m. Need m*8.
    # Use leaq (,%r12,8) or shl.
    leaq    (,%r12,8), %r11         # r11 = m * 8  (row stride in bytes)

    movq    %r12, %r8
    andq    $-4, %r8                # r8 = m & ~3  (vector loop limit)

    /* ------------------------------------------------------------
     * Pointers for the outer loop:
     *   rax = current row of A (starts at A)
     *   rdx = current element of r (starts at r)
     *   rbx = current element of q (starts at q)
     * ---------------------------------------------------------- */
    movq    %r14, %rax              # current row of A
    movq    %r10, %rdx              # current r

    /* ------------------------------------------------------------
     * Zero the output vector s (length m)
     * ---------------------------------------------------------- */
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = 0
    xorq    %rcx, %rcx              # rcx = element index
.Lzero_vec:
    cmpq    %r8, %rcx
    jge     .Lzero_scalar
    vmovupd %ymm0, (%r15,%rcx,8)    # store 4 zeros
    addq    $4, %rcx
    jmp     .Lzero_vec
.Lzero_scalar:
    cmpq    %r12, %rcx
    jge     .Louter_loop
    movq    $0, (%r15,%rcx,8)       # scalar store
    incq    %rcx
    jmp     .Lzero_scalar

/* ================================================================
 * Outer loop over rows i = 0 .. n-1
 * =============================================================== */
.Louter_loop:
    /* Load r[i] and broadcast to all 4 lanes of ymm1 */
    vmovsd  (%rdx), %xmm1           # load r[i] (low 64 bits)
    vbroadcastsd %xmm1, %ymm1       # ymm1 = {r[i], r[i], r[i], r[i]}

    /* Accumulators for q[i] */
    vxorpd  %ymm0, %ymm0, %ymm0     # ymm0 = vector accumulator (4 partial sums)
    vxorpd  %xmm5, %xmm5, %xmm5     # xmm5 = scalar remainder accumulator

    xorq    %rcx, %rcx              # inner loop index j = 0

/* ------------------------------------------------------------
 * Vectorized inner loop (j = 0; j < m&~3; j += 4)
 * ---------------------------------------------------------- */
.Linner_vec:
    cmpq    %r8, %rcx
    jge     .Linner_scalar

    vmovupd (%rax,%rcx,8), %ymm2    # load A[i, j..j+3]
    vmovupd (%rbp,%rcx,8), %ymm3    # load p[j..j+3]

    /* q_acc += A_chunk * p_chunk */
    vfmadd231pd %ymm2, %ymm3, %ymm0 # ymm0 = ymm2 * ymm3 + ymm0

    /* s[j..j+3] += r[i] * A_chunk */
    vmovupd (%r15,%rcx,8), %ymm4    # load s[j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm4 # ymm4 = ymm1 * ymm2 + ymm4
    vmovupd %ymm4, (%r15,%rcx,8)    # store updated s

    addq    $4, %rcx
    jmp     .Linner_vec

/* ------------------------------------------------------------
 * Scalar remainder inner loop (j = m&~3; j < m; j++)
 * ---------------------------------------------------------- */
.Linner_scalar:
    cmpq    %r12, %rcx
    jge     .Lhoriz_reduce

    vmovsd  (%rax,%rcx,8), %xmm2    # A_ij
    vmovsd  (%rbp,%rcx,8), %xmm3    # p_j

    /* scalar q accumulation */
    vmulsd  %xmm2, %xmm3, %xmm6     # xmm6 = A_ij * p_j
    vaddsd  %xmm6, %xmm5, %xmm5     # xmm5 += xmm6

    /* scalar s update: s_j += r[i] * A_ij */
    vmovsd  (%r15,%rcx,8), %xmm4    # load s_j
    vmulsd  %xmm1, %xmm2, %xmm6     # xmm6 = r[i] * A_ij  (xmm1 low lane = r[i])
    vaddsd  %xmm6, %xmm4, %xmm6     # xmm6 += s_j
    vmovsd  %xmm6, (%r15,%rcx,8)    # store s_j

    incq    %rcx
    jmp     .Linner_scalar

/* ------------------------------------------------------------
 * Horizontal reduction of ymm0 (4 partial sums) + scalar remainder
 * ---------------------------------------------------------- */
.Lhoriz_reduce:
    vextractf128 $1, %ymm0, %xmm6   # xmm6 = high 128 bits of ymm0
    vaddpd  %xmm6, %xmm0, %xmm0     # xmm0 = low+high (2 sums)
    vhaddpd %xmm0, %xmm0, %xmm0     # xmm0 = [sum0+sum1, sum0+sum1]
    vaddsd  %xmm5, %xmm0, %xmm0     # add scalar remainder
    vmovsd  %xmm0, (%rbx)           # store q[i]

/* ------------------------------------------------------------
 * Advance to next row / element
 * ---------------------------------------------------------- */
    addq    $8, %rbx                # q++
    addq    $8, %rdx                # r++
    addq    %r11, %rax              # A += row_stride (m*8)

    decq    %r13                    # n--
    jnz     .Louter_loop

/* ------------------------------------------------------------
 * Epilogue
 * ---------------------------------------------------------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size bicg, .-bicg
