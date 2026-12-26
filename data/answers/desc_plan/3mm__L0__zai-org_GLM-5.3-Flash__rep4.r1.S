/* mm3: G = (A*B) * (C*D) computed as E = A*B, F = C*D, G = E*F,
 * where E and F are caller-provided scratch matrices.
 *
 * "axpy" formulation: for each output row i, zero the row, then for each
 * k broadcast left[i][k] and add broadcast*right_row[j..j+3] across the
 * row with 256-bit AVX, followed by a scalar tail for (inner mod 4)
 * elements.
 *
 * Fix over the previous version: the k loop previously paired
 * left[i][0] with right[k_count-1] (right rows descended while the
 * left element pointer ascended without any matching offset).  The k
 * loop now uses an ascending counter with the right row pointer and
 * left element pointer both ascending in lock-step, so left[i][k] is
 * correctly paired with right[k][j].  The left-row pointer needed for
 * the next outer iteration is now also tracked correctly (it is simply
 * the running row base, decremented by the left row stride once per
 * outer iteration, instead of relying on the k loop's pointer being a
 * valid row base afterwards).
 */

    .text
    .globl  mm3
    .p2align 4
    .type   mm3, @function

/* ---- one generic matrix-multiply phase -------------------------------
 * MATMUL OCOFF, ICOFF, KCOFF, LBASE, LSTR, RBASE, RSTR, OBASE, OSTR
 *   OCOFF/ICOFF/KCOFF : (%rsp) slots holding outer/inner/k counts
 *   LBASE/RBASE/OBASE : registers holding left / right / output base
 *   LSTR/RSTR/OSTR    : (%rsp) slots holding byte row strides
 *
 * Register usage inside the macro:
 *   r10 : descending output-row pointer   (persists whole outer loop)
 *   rax : descending left-row pointer     (persists whole outer loop)
 *   r8  : running left element pointer (left[i][k], k ascending)
 *   rcx : running right row pointer  (right[k][*], k ascending)
 *   r11 : k-loop counter
 *   rsi : byte offset into the output row (inner loops)
 *   rdi : vector byte length, rdx : full row byte length (scratch)
 *   ymm0: broadcast of left[i][k], ymm1: accumulator, ymm2: product,
 *   ymm3: zero
 *--------------------------------------------------------------------- */
.macro MATMUL OCOFF, ICOFF, KCOFF, LBASE, LSTR, RBASE, RSTR, OBASE, OSTR
    vpxor  %ymm3, %ymm3, %ymm3                 /* row-zeroing register */

    /* r10 = OBASE + (outer_count-1)*OSTR  (descending) */
    movq   \OCOFF(%rsp), %rdx
    decq   %rdx
    imul   \OSTR, %rdx
    leaq   (\OBASE, %rdx), %r10

    /* rax = LBASE + (outer_count-1)*LSTR  (descending) */
    movq   \OCOFF(%rsp), %rax
    decq   %rax
    imul   \LSTR, %rax
    addq   \LBASE, %rax

L\@outer:
    /* ---------- zero the output row ---------- */
    movq   \ICOFF(%rsp), %rdi                  /* inner count (elements) */
    movq   %rdi, %rcx
    andq   $-4, %rcx                           /* full 4-double chunks   */
    shlq   $3, %rcx
    addq   %r10, %rcx                          /* vector-zero end ptr    */
    movq   %r10, %r8
L\@vz:
    cmpq   %rcx, %r8                           /* guard for 0 chunks     */
    jae    L\@tz
L\@vzb:
    vmovups %ymm3, (%r8)
    addq   $32, %r8
    cmpq   %rcx, %r8
    jb     L\@vzb
L\@tz:
    leaq   (%r10, %rdi, 8), %rdx               /* full row end pointer   */
L\@tzb:
    cmpq   %rdx, %r8                           /* scalar tail: 0..3 elems*/
    jae    L\@zdone
    vmovsd %xmm3, (%r8)
    addq   $8, %r8
    jmp    L\@tzb
L\@zdone:

    /* ---------- accumulate: out_row[j] += left[i][k]*right[k][j] ------ */
    movq   \KCOFF(%rsp), %r11                  /* k counter (>= 1)       */
    movq   \RBASE, %rcx                        /* right row, k ascending */
    movq   %rax, %r8                           /* left element, k asc.   */

L\@k:
    vbroadcastsd (%r8), %ymm0                   /* left[i][k] -> all lanes*/

    /* vector part: floor(inner/4) chunks of 4 doubles */
    movq   \ICOFF(%rsp), %rdi
    andq   $-4, %rdi
    shlq   $3, %rdi                             /* vector byte length     */
    xorl   %esi, %esi                           /* j byte offset = 0      */
L\@vchk:
    cmpq   %rdi, %rsi
    jae    L\@taila                             /* guard for 0 chunks     */
L\@vacc:
    vmovups (%r10, %rsi), %ymm1                 /* out[j..j+3]            */
    vmovups (%rcx, %rsi), %ymm2                 /* right[k][j..j+3]       */
    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm1, %ymm2, %ymm2
    vmovups %ymm2, (%r10, %rsi)
    addq   $32, %rsi
    cmpq   %rdi, %rsi
    jb     L\@vacc

L\@taila:
    /* scalar tail: remaining 0..3 elements */
    movq   \ICOFF(%rsp), %rdx
    shlq   $3, %rdx                             /* full row byte length   */
L\@ta:
    cmpq   %rdx, %rsi
    jae    L\@kend
    vmovsd (%r10, %rsi), %xmm1                  /* out[j]                 */
    vmovsd (%rcx, %rsi), %xmm2                  /* right[k][j]            */
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm1, %xmm2, %xmm2                  /* out + bc*right         */
    vmovsd %xmm2, (%r10, %rsi)
    addq   $8, %rsi
    jmp    L\@ta

L\@kend:
    /* next k: advance both the left element and the right row */
    addq   $8, %r8
    addq   \RSTR, %rcx
    decq   %r11
    jnz    L\@k

    /* next (descending) outer iteration: both r10 and rax are valid row
     * bases here, so just step down one row each. */
    subq   \OSTR, %r10
    subq   \LSTR, %rax
    cmpq   \OBASE, %r10
    jae    L\@outer
.endm

mm3:
    pushq  %rbp
    pushq  %rbx
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15
    subq   $96, %rsp

    /* save sizes: ni, nj, nk, nm, nl */
    movq   %rdi, 0(%rsp)
    movq   %rsi, 8(%rsp)
    movq   %rdx, 16(%rsp)
    movq   %r8,  24(%rsp)
    movq   %rcx, 32(%rsp)

    /* stack arguments (entry offsets + 48 for pushes + 96 for frame):
     *   A at 152, B at 160, F at 168, C at 176, D at 184, G at 192 */
    movq   152(%rsp), %r14                      /* A */
    movq   160(%rsp), %r15                      /* B */
    movq   168(%rsp), %r13                      /* F */
    movq   176(%rsp), %rbx                      /* C */
    movq   184(%rsp), %r12                      /* D */
    movq   192(%rsp), %rbp                      /* G */
                                                /* E stays in %r9 */

    /* byte strides: 8*nj, 8*nk, 8*nm, 8*nl */
    movq   %rsi, %rax
    shlq   $3, %rax
    movq   %rax, 40(%rsp)
    movq   %rdx, %rax
    shlq   $3, %rax
    movq   %rax, 48(%rsp)
    movq   %r8,  %rax
    shlq   $3, %rax
    movq   %rax, 56(%rsp)
    movq   %rcx, %rax
    shlq   $3, %rax
    movq   %rax, 64(%rsp)

    /* E = A * B :  outer ni, k nk, inner nj */
    MATMUL 0, 8, 16, %r14, 48(%rsp), %r15, 40(%rsp), %r9, 40(%rsp)

    /* F = C * D :  outer nj, k nm, inner nl */
    MATMUL 8, 32, 24, %rbx, 56(%rsp), %r12, 64(%rsp), %r13, 64(%rsp)

    /* G = E * F :  outer ni, k nj, inner nl */
    MATMUL 0, 32, 8, %r9, 40(%rsp), %r13, 64(%rsp), %rbp, 64(%rsp)

    vzeroupper
    addq   $96, %rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack, "", @progbits
