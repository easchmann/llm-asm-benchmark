/*
 * bicg.S - x86-64 implementation of the BiCG kernel
 * Computes: s = A^T * r   (size m)
 *           q = A   * p   (size n)
 * A is n x m row-major.
 */
#include <sys/asm.h>

.section .text
.global bicg
.type   bicg, @function

bicg:
    /* ------------------------------------------------------------
     * Prologue: fetch 7th argument (r) before we touch the stack,
     * save callee-saved RBX, set up invariants.
     * ---------------------------------------------------------- */
    mov     8(%rsp), %r10            # r pointer (7th argument)
    push    %rbx                     # save callee-saved RBX

    mov     %rdi, %r11               # R11 = m (original)
    mov     %rdx, %rax               # RAX = row_ptr = A
    mov     %rdi, %rbx               # RBX = m
    and     $~3, %rbx                # RBX = vector_limit = m & ~3
    lea     (,%rdi,8), %rdx          # RDX = m8 = m * 8 (row stride in bytes)

    /* ------------------------------------------------------------
     * Zero the output vector s (length m)
     * ---------------------------------------------------------- */
    vxorpd  %ymm0, %ymm0, %ymm0      # YMM0 = 0.0
    xor     %rdi, %rdi               # j = 0

.Lzero_vec:
    cmp     %rbx, %rdi
    jae     .Lzero_scalar
    vmovupd %ymm0, (%rcx,%rdi,8)     # store 4 zeros to s[j]
    add     $4, %rdi
    jmp     .Lzero_vec

.Lzero_scalar:
    cmp     %r11, %rdi
    jae     .Lzero_done
    vmovsd  %xmm0, (%rcx,%rdi,8)     # store scalar zero
    inc     %rdi
    jmp     .Lzero_scalar

.Lzero_done:
    /* ------------------------------------------------------------
     * Main fused outer loop over rows i = 0 .. n-1
     * RSI = n (decremented each iteration)
     * R10 = current r element pointer
     * R8  = current q element pointer
     * RAX = current row of A
     * ---------------------------------------------------------- */
    test    %rsi, %rsi
    jz      .Lend_main

.Louter_loop:
    /* Broadcast r[i] to all lanes of YMM4 */
    vmovsd  (%r10), %xmm4
    vbroadcastsd %xmm4, %ymm4

    vxorpd  %ymm0, %ymm0, %ymm0      # clear q accumulator (YMM0)
    xor     %rdi, %rdi               # j = 0

    /* ---------- Vector inner loop (4 doubles per iteration) ---------- */
.Linner_vec:
    cmp     %rbx, %rdi
    jae     .Linner_scalar

    vmovupd (%rax,%rdi,8), %ymm2     # load A[i, j..j+3]
    vmovupd (%r9,%rdi,8), %ymm3      # load p[j..j+3]
    vmovupd (%rcx,%rdi,8), %ymm1     # load s[j..j+3]

    vmulpd  %ymm3, %ymm2, %ymm5      # YMM5 = A * p
    vaddpd  %ymm5, %ymm0, %ymm0      # accumulate into q partial sums

    vmulpd  %ymm4, %ymm2, %ymm5      # YMM5 = A * r[i]
    vaddpd  %ymm5, %ymm1, %ymm1      # update s vector
    vmovupd %ymm1, (%rcx,%rdi,8)     # store updated s[j..j+3]

    add     $4, %rdi
    jmp     .Linner_vec

    /* ---------- Scalar remainder loop (1 double per iteration) ------- */
.Linner_scalar:
    cmp     %r11, %rdi
    jae     .Linner_done

    movsd   (%rax,%rdi,8), %xmm2     # A_ij
    movsd   (%r9,%rdi,8), %xmm3      # p_j
    mulsd   %xmm3, %xmm2             # A_ij * p_j
    addsd   %xmm2, %xmm0             # accumulate into low lane of YMM0

    movsd   (%rcx,%rdi,8), %xmm1     # s_j
    movsd   (%rax,%rdi,8), %xmm2     # reload A_ij
    mulsd   %xmm4, %xmm2             # A_ij * r[i]  (xmm4 = low lane of ymm4)
    addsd   %xmm2, %xmm1             # s_j += A_ij * r[i]
    movsd   %xmm1, (%rcx,%rdi,8)     # store s_j

    inc     %rdi
    jmp     .Linner_scalar

    /* ---------- Horizontal reduction of YMM0 -> scalar q[i] ---------- */
.Linner_done:
    vextractf128 $1, %ymm0, %xmm1    # high 128 bits
    vaddpd  %xmm1, %xmm0, %xmm0      # add high to low (packed)
    vmovhlps %xmm0, %xmm1            # high 64 -> low 64 of xmm1
    vaddsd  %xmm1, %xmm0, %xmm0      # final scalar sum
    vmovsd  %xmm0, (%r8)             # store q[i]

    /* ---------- Advance pointers for next row ------------------------ */
    add     %rdx, %rax               # row_ptr += m8
    add     $8, %r8                  # q_ptr   += 8
    add     $8, %r10                 # r_ptr   += 8
    dec     %rsi                     # n--
    jnz     .Louter_loop

.Lend_main:
    pop     %rbx                     # restore callee-saved RBX
    ret

.size bicg, .-bicg
