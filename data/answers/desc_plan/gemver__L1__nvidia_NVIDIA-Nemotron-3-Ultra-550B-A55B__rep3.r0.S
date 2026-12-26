/* gemver.S - x86-64 AVX2 implementation of the GEMVER kernel */
#include <sys/asm.h>

.text
.globl gemver
.type gemver, @function
.align 16

gemver:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers, load stack arguments
     * ---------------------------------------------------------- */
    /* Stack on entry (RSP points to return address):
     *  0(%rsp)   return address
     *  8(%rsp)   u2
     * 16(%rsp)   v2
     * 24(%rsp)   w
     * 32(%rsp)   x
     * 40(%rsp)   y
     * 48(%rsp)   z
     */
    /* Save callee-saved registers we will use (5 pushes = 40 bytes,
     * keeps 16-byte stack alignment because entry RSP ≡ 8 (mod 16)). */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Now load the six stack arguments. Offsets are relative to the
     * new RSP (original RSP - 40). */
    movq    48(%rsp), %r8      /* u2 */
    movq    56(%rsp), %r9      /* v2 */
    movq    64(%rsp), %r10     /* w  */
    movq    72(%rsp), %r11     /* x  */
    movq    80(%rsp), %r12     /* y  */
    movq    88(%rsp), %r13     /* z  */

    /* Register assignment after prologue:
     * RBX = n (constant)
     * RDI = vector_limit = n & -4
     * RSI = A (base pointer, unchanged)
     * RDX = u1
     * RCX = v1
     * R8  = u2
     * R9  = v2
     * R10 = w
     * R11 = x
     * R12 = y
     * R13 = z
     * R14 = primary loop counter (i or j)
     * R15 = row pointer for A
     * XMM0 = alpha
     * XMM1 = beta
     */
    movq    %rdi, %rbx         /* RBX = n */
    movq    %rbx, %rdi
    andq    $-4, %rdi          /* RDI = vector_limit (largest multiple of 4 ≤ n) */
    movq    %rsi, %r15         /* R15 = row pointer = A */

    /* ------------------------------------------------------------
     * Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
     * ---------------------------------------------------------- */
    xorl    %r14d, %r14d       /* i = 0 */
.phase1_outer:
    /* Broadcast u1[i] and u2[i] to YMM2, YMM3 */
    vbroadcastsd (%rdx,%r14,8), %ymm2   /* u1[i] */
    vbroadcastsd (%r8,%r14,8), %ymm3    /* u2[i] */

    xorl    %eax, %eax       /* j = 0 */
    cmpq    %rdi, %rax
    jge     .phase1_scalar_entry

.phase1_vector:
    vmovupd (%rcx,%rax,8), %ymm4        /* v1[j:j+3] */
    vmovupd (%r9,%rax,8), %ymm5         /* v2[j:j+3] */
    vmulpd  %ymm2, %ymm4, %ymm4         /* u1[i]*v1 */
    vmulpd  %ymm3, %ymm5, %ymm5         /* u2[i]*v2 */
    vaddpd  %ymm5, %ymm4, %ymm4         /* u1*v1 + u2*v2 */
    vmovupd (%r15,%rax,8), %ymm5        /* A[i][j:j+3] */
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r15,%rax,8)        /* store back */
    addq    $4, %rax
    cmpq    %rdi, %rax
    jl      .phase1_vector

.phase1_scalar_entry:
    cmpq    %rbx, %rax
    jge     .phase1_next_row

.phase1_scalar:
    vmovsd  (%rcx,%rax,8), %xmm4        /* v1[j] */
    vmovsd  (%r9,%rax,8), %xmm5         /* v2[j] */
    vmulsd  %xmm2, %xmm4, %xmm4         /* u1[i]*v1[j] */
    vmulsd  %xmm3, %xmm5, %xmm5         /* u2[i]*v2[j] */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%r15,%rax,8), %xmm5        /* A[i][j] */
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r15,%rax,8)
    incq    %rax
    cmpq    %rbx, %rax
    jl      .phase1_scalar

.phase1_next_row:
    /* Advance row pointer by n*8 bytes */
    leaq    (%r15,%rbx,8), %r15
    incq    %r14
    cmpq    %rbx, %r14
    jl      .phase1_outer

    /* ------------------------------------------------------------
     * Phase 2: x[i] += beta * Σ_j A[j][i] * y[j]
     * Reordered as row-wise rank-1 update for cache efficiency.
     * ---------------------------------------------------------- */
    movq    %rsi, %r15         /* reset row pointer to A */
    xorl    %r14d, %r14d       /* j = 0 */
.phase2_outer:
    vmovsd  (%r12,%r14,8), %xmm2        /* y[j] */
    vmulsd  %xmm1, %xmm2, %xmm2         /* beta * y[j] */
    vbroadcastsd %xmm2, %ymm2           /* broadcast to YMM2 */

    xorl    %eax, %eax       /* i = 0 */
    cmpq    %rdi, %rax
    jge     .phase2_scalar_entry

.phase2_vector:
    vmovupd (%r15,%rax,8), %ymm3        /* A[j][i:i+3] */
    vmovupd (%r11,%rax,8), %ymm4        /* x[i:i+3] */
    vmulpd  %ymm2, %ymm3, %ymm3         /* (beta*y[j]) * A[j][i] */
    vaddpd  %ymm3, %ymm4, %ymm4         /* x += ... */
    vmovupd %ymm4, (%r11,%rax,8)
    addq    $4, %rax
    cmpq    %rdi, %rax
    jl      .phase2_vector

.phase2_scalar_entry:
    cmpq    %rbx, %rax
    jge     .phase2_next_row

.phase2_scalar:
    vmovsd  (%r15,%rax,8), %xmm3        /* A[j][i] */
    vmovsd  (%r11,%rax,8), %xmm4        /* x[i] */
    vmulsd  %xmm2, %xmm3, %xmm3         /* (beta*y[j]) * A[j][i] */
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)
    incq    %rax
    cmpq    %rbx, %rax
    jl      .phase2_scalar

.phase2_next_row:
    leaq    (%r15,%rbx,8), %r15
    incq    %r14
    cmpq    %rbx, %r14
    jl      .phase2_outer

    /* ------------------------------------------------------------
     * Phase 3: x[i] += z[i]
     * ---------------------------------------------------------- */
    xorl    %r14d, %r14d       /* i = 0 */
    cmpq    %rdi, %r14
    jge     .phase3_scalar_entry

.phase3_vector:
    vmovupd (%r11,%r14,8), %ymm2        /* x[i:i+3] */
    vmovupd (%r13,%r14,8), %ymm3        /* z[i:i+3] */
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%r14,8)
    addq    $4, %r14
    cmpq    %rdi, %r14
    jl      .phase3_vector

.phase3_scalar_entry:
    cmpq    %rbx, %r14
    jge     .phase4_setup

.phase3_scalar:
    vmovsd  (%r11,%r14,8), %xmm2
    vmovsd  (%r13,%r14,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%r14,8)
    incq    %r14
    cmpq    %rbx, %r14
    jl      .phase3_scalar

    /* ------------------------------------------------------------
     * Phase 4: w[i] += alpha * Σ_j A[i][j] * x[j]
     * ---------------------------------------------------------- */
.phase4_setup:
    movq    %rsi, %r15         /* reset row pointer to A */
    xorl    %r14d, %r14d       /* i = 0 */
.phase4_outer:
    vxorpd  %ymm2, %ymm2, %ymm2         /* accumulator = 0 */

    xorl    %eax, %eax       /* j = 0 */
    cmpq    %rdi, %rax
    jge     .phase4_scalar_entry

.phase4_vector:
    vmovupd (%r15,%rax,8), %ymm3        /* A[i][j:j+3] */
    vmovupd (%r11,%rax,8), %ymm4        /* x[j:j+3] */
    vmulpd  %ymm4, %ymm3, %ymm3         /* A * x */
    vaddpd  %ymm3, %ymm2, %ymm2         /* accumulate */
    addq    $4, %rax
    cmpq    %rdi, %rax
    jl      .phase4_vector

.phase4_scalar_entry:
    cmpq    %rbx, %rax
    jge     .phase4_hsum

.phase4_scalar:
    vmovsd  (%r15,%rax,8), %xmm3        /* A[i][j] */
    vmovsd  (%r11,%rax,8), %xmm4        /* x[j] */
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2         /* add to low lane of YMM2 */
    incq    %rax
    cmpq    %rbx, %rax
    jl      .phase4_scalar

    /* Horizontal sum of YMM2 (4 doubles) */
.phase4_hsum:
    vextractf128 $1, %ymm2, %xmm3       /* high 128 bits */
    vaddpd  %xmm3, %xmm2, %xmm2         /* add high to low */
    vhaddpd %xmm2, %xmm2, %xmm2         /* horizontal add within low 128 */
    /* Now low 64 bits of XMM2 contain the full dot product */

    vmulsd  %xmm0, %xmm2, %xmm2         /* multiply by alpha */
    vmovsd  (%r10,%r14,8), %xmm3        /* w[i] */
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r14,8)        /* store w[i] */

    leaq    (%r15,%rbx,8), %r15         /* next row */
    incq    %r14
    cmpq    %rbx, %r14
    jl      .phase4_outer

    /* ------------------------------------------------------------
     * Epilogue: restore callee-saved registers and return
     * ---------------------------------------------------------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
