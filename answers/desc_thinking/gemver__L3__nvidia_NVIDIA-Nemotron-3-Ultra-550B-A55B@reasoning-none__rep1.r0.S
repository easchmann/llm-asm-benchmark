/*
 * gemver implementation for x86-64 (AVX2).
 * System V AMD64 ABI. AT&T syntax.
 */
#include <sys/cdefs.h>

#define A          %rdi     // n
#define ALPHA      %xmm0
#define BETA       %xmm1
#define A_MAT      %rsi
#define U1         %rdx
#define V1         %rcx
#define U2         %r8
#define V2         %r9
#define W          16(%rsp)
#define X          24(%rsp)
#define Y          32(%rsp)
#define Z          40(%rsp)

#define TMP_RDI    %rdi
#define TMP_RSI    %rsi
#define TMP_RDX    %rdx
#define TMP_RCX    %rcx
#define TMP_R8     %r8
#define TMP_R9     %r9
#define TMP_R10    %r10
#define TMP_R11    %r11
#define TMP_R12    %r12
#define TMP_R13    %r13
#define TMP_R14    %r14
#define TMP_R15    %r15

#define V_ZERO     %ymm0
#define V_ALPHA    %ymm1
#define V_BETA     %ymm2
#define V_U1       %ymm3
#define V_V1       %ymm4
#define V_U2       %ymm5
#define V_V2       %ymm6
#define V_TMP0     %ymm7
#define V_TMP1     %ymm8
#define V_TMP2     %ymm9
#define V_TMP3     %ymm10
#define V_TMP4     %ymm11
#define V_TMP5     %ymm12
#define V_TMP6     %ymm13
#define V_TMP7     %ymm14
#define V_TMP8     %ymm15

.text
.balign 32
.globl gemver
.type gemver, @function
gemver:
    /* ------------------------------------------------------------
     * Prologue – save callee-saved registers and arguments passed
     * on the stack (w, x, y, z).
     * ----------------------------------------------------------*/
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save stack arguments */
    movq    W, %r12          // w
    movq    X, %r13          // x
    movq    Y, %r14          // y
    movq    Z, %r15          // z

    /* n in %rdi, A in %rsi, u1 in %rdx, v1 in %rcx,
     * u2 in %r8, v2 in %r9                              */
    movq    %rdi, TMP_R10    // n
    movq    %rsi, TMP_R11    // A

    /* Broadcast alpha / beta to full YMM */
    vbroadcastsd ALPHA, V_ALPHA
    vbroadcastsd BETA,  V_BETA
    vxorpd  V_ZERO, V_ZERO, V_ZERO

    /* ------------------------------------------------------------
     * 1) A += outer(u1,v1) + outer(u2,v2)
     *    Row i : A[i,:] += u1[i]*v1[:] + u2[i]*v2[:]
     * ----------------------------------------------------------*/
    xorq    TMP_RAX, TMP_RAX         // i = 0
.Louter_i:
    cmpq    TMP_R10, TMP_RAX
    jge     .Louter_i_done

    /* Load u1[i], u2[i] and broadcast */
    vmovsd  (U1, TMP_RAX, 8), V_TMP0
    vbroadcastsd V_TMP0, V_U1
    vmovsd  (U2, TMP_RAX, 8), V_TMP0
    vbroadcastsd V_TMP0, V_U2

    /* Pointer to row i of A */
    leaq    (TMP_R11, TMP_RAX, 8), TMP_RDI
    imulq   TMP_R10, TMP_RAX, TMP_RSI   // i*n in RSI (bytes later *8)
    salq    $3, TMP_RSI                // byte offset i*n*8
    leaq    (TMP_R11, TMP_RSI), TMP_RDI // &A[i][0]

    xorq    TMP_RDX, TMP_RDX         // j = 0
.Louter_j:
    cmpq    TMP_R10, TMP_RDX
    jge     .Louter_j_done

    /* Process 4 doubles per iteration (AVX2 256-bit) */
    subq    $4, TMP_R10
    jl      .Louter_j_tail

.Louter_j_vec:
    /* Load v1[0..3], v2[0..3] */
    vmovupd (V1, TMP_RDX, 8), V_V1
    vmovupd (V2, TMP_RDX, 8), V_V2

    /* u1[i]*v1 + u2[i]*v2 */
    vmulpd  V_U1, V_V1, V_TMP0
    vfmadd231pd V_U2, V_V2, V_TMP0    // tmp0 += u2*v2

    /* Load A row elements */
    vmovupd (TMP_RDI, TMP_RDX, 8), V_TMP1
    vaddpd  V_TMP0, V_TMP1, V_TMP1
    vmovupd V_TMP1, (TMP_RDI, TMP_RDX, 8)

    addq    $4, TMP_RDX
    cmpq    TMP_R10, TMP_RDX
    jl      .Louter_j_vec

    addq    $4, TMP_R10               // restore n
.Louter_j_tail:
    /* Scalar tail */
    cmpq    TMP_R10, TMP_RDX
    jge     .Louter_j_done
.Louter_j_scalar:
    vmovsd  (V1, TMP_RDX, 8), V_TMP0
    vmovsd  (V2, TMP_RDX, 8), V_TMP2
    vmulsd  V_U1, V_TMP0, V_TMP0
    vfmadd231sd V_U2, V_TMP2, V_TMP0
    vaddsd  (TMP_RDI, TMP_RDX, 8), V_TMP0, V_TMP0
    vmovsd  V_TMP0, (TMP_RDI, TMP_RDX, 8)
    incq    TMP_RDX
    cmpq    TMP_R10, TMP_RDX
    jl      .Louter_j_scalar

.Louter_j_done:
    incq    TMP_RAX
    jmp     .Louter_i
.Louter_i_done:

    /* ------------------------------------------------------------
     * 2) x += beta * A^T * y + z
     *    We compute A^T * y by iterating columns (dot products).
     * ----------------------------------------------------------*/
    /* Zero accumulator array for A^T * y in xmm/ymm registers
     * We'll accumulate directly into x (which already holds old x). */
    /* First load z into xmm/ymm and add to x later. But easier:
     * x = x + beta*(A^T*y) + z.
     * We'll compute beta*(A^T*y) into a temporary vector and add. */

    /* Use xmm/ymm registers to hold partial sums for 4 elements of x */
    /* Since n is arbitrary, we process x in chunks of 4. */
    xorq    TMP_RAX, TMP_RAX          // j = 0 (column index)
.Latx_j:
    cmpq    TMP_R10, TMP_RAX
    jge     .Latx_j_done

    /* Process 4 columns at a time */
    subq    $4, TMP_R10
    jl      .Latx_j_tail

.Latx_j_vec:
    vxorpd  V_TMP0, V_TMP0, V_TMP0    // accumulators for 4 columns
    xorq    TMP_RDX, TMP_RDX          // i = 0
.Latx_i_vec:
    cmpq    TMP_R10, TMP_RDX
    jge     .Latx_i_vec_done

    /* Load y[i] */
    vmovsd  (Y, TMP_RDX, 8), V_TMP1
    vbroadcastsd V_TMP1, V_TMP1

    /* Load A[i, j..j+3] */
    vmovupd (TMP_R11, TMP_RDX, 8), V_TMP2   // A[i][j] - wait, need stride n
    /* Correct: A is row-major, row i starts at A + i*n.
     * Column j elements are at A + i*n + j.
     * For 4 columns j..j+3, we need 4 separate loads or gather.
     * AVX2 has no scatter/gather for double. Do scalar loads per column. */
    /* Fallback: scalar per column inside vector loop over i. */
    /* We'll change strategy: compute each column separately using dot product. */

    /* Abort vector column loop; switch to per-column dot product. */
    jmp .Latx_j_scalar_setup

.Latx_i_vec_done:
    /* Multiply accumulators by beta and add to x + z */
    vmulpd  V_BETA, V_TMP0, V_TMP0
    vmovupd (X, TMP_RAX, 8), V_TMP1
    vaddpd  V_TMP0, V_TMP1, V_TMP1
    vmovupd (Z, TMP_RAX, 8), V_TMP2
    vaddpd  V_TMP2, V_TMP1, V_TMP1
    vmovupd V_TMP1, (X, TMP_RAX, 8)

    addq    $4, TMP_RAX
    addq    $4, TMP_R10
    jmp     .Latx_j

.Latx_j_tail:
    addq    $4, TMP_R10
.Latx_j_scalar_setup:
    /* Scalar per column */
    movq    TMP_RAX, TMP_RDX        // j
.Latx_j_scalar:
    cmpq    TMP_R10, TMP_RDX
    jge     .Latx_j_done

    vxorpd  V_TMP0, V_TMP0, V_TMP0  // accumulator
    xorq    TMP_RCX, TMP_RCX        // i = 0
.Latx_i_scalar:
    cmpq    TMP_R10, TMP_RCX
    jge     .Latx_i_scalar_done

    /* y[i] */
    vmovsd  (Y, TMP_RCX, 8), V_TMP1
    /* A[i*n + j] */
    movq    TMP_R10, TMP_RSI
    imulq   TMP_RCX, TMP_RSI        // i*n
    addq    TMP_RDX, TMP_RSI        // +j
    vmovsd  (TMP_R11, TMP_RSI, 8), V_TMP2
    vmulsd  V_TMP1, V_TMP2, V_TMP2
    vaddsd  V_TMP2, V_TMP0, V_TMP0
    incq    TMP_RCX
    jmp     .Latx_i_scalar

.Latx_i_scalar_done:
    /* x[j] += beta*acc + z[j] */
    vmulsd  V_BETA, V_TMP0, V_TMP0
    vaddsd  (X, TMP_RDX, 8), V_TMP0, V_TMP0
    vaddsd  (Z, TMP_RDX, 8), V_TMP0, V_TMP0
    vmovsd  V_TMP0, (X, TMP_RDX, 8)

    incq    TMP_RDX
    jmp     .Latx_j_scalar

.Latx_j_done:

    /* ------------------------------------------------------------
     * 3) w += alpha * A * x   (x is already updated)
     * ----------------------------------------------------------*/
    xorq    TMP_RAX, TMP_RAX          // i = 0
.Lax_i:
    cmpq    TMP_R10, TMP_RAX
    jge     .Lax_i_done

    vxorpd  V_TMP0, V_TMP0, V_TMP0    // accumulator for w[i]
    xorq    TMP_RDX, TMP_RDX          // j = 0
.Lax_j:
    cmpq    TMP_R10, TMP_RDX
    jge     .Lax_j_done

    /* Vectorized 4 at a time */
    subq    $4, TMP_R10
    jl      .Lax_j_tail

.Lax_j_vec:
    /* Load A[i, j..j+3] */
    vmovupd (TMP_R11, TMP_RAX, 8), V_TMP1   // WRONG stride again
    /* Need row i base */
    movq    TMP_R10, TMP_RSI
    imulq   TMP_RAX, TMP_RSI        // i*n
    salq    $3, TMP_RSI             // byte offset
    leaq    (TMP_R11, TMP_RSI), TMP_RDI // row i base
    vmovupd (TMP_RDI, TMP_RDX, 8), V_TMP1
    vmovupd (X, TMP_RDX, 8), V_TMP2
    vmulpd  V_TMP1, V_TMP2, V_TMP1
    vaddpd  V_TMP1, V_TMP0, V_TMP0

    addq    $4, TMP_RDX
    addq    $4, TMP_R10
    jmp     .Lax_j_vec

.Lax_j_tail:
    addq    $4, TMP_R10
.Lax_j_scalar:
    cmpq    TMP_R10, TMP_RDX
    jge     .Lax_j_done
    movq    TMP_R10, TMP_RSI
    imulq   TMP_RAX, TMP_RSI
    addq    TMP_RDX, TMP_RSI
    vmovsd  (TMP_R11, TMP_RSI, 8), V_TMP1
    vmovsd  (X, TMP_RDX, 8), V_TMP2
    vmulsd  V_TMP1, V_TMP2, V_TMP1
    vaddsd  V_TMP1, V_TMP0, V_TMP0
    incq    TMP_RDX
    jmp     .Lax_j_scalar

.Lax_j_done:
    /* Horizontal sum of V_TMP0 (ymm) */
    vextractf128 $1, V_TMP0, V_TMP1
    vaddpd  V_TMP1, V_TMP0, V_TMP0
    vhaddpd V_TMP0, V_TMP0, V_TMP0
    vhaddpd V_TMP0, V_TMP0, V_TMP0
    vmulsd  V_ALPHA, V_TMP0, V_TMP0
    vaddsd  (W, TMP_RAX, 8), V_TMP0, V_TMP0
    vmovsd  V_TMP0, (W, TMP_RAX, 8)

    incq    TMP_RAX
    jmp     .Lax_i

.Lax_i_done:

    /* ------------------------------------------------------------
     * Epilogue
     * ----------------------------------------------------------*/
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
