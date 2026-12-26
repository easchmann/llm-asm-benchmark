# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# Computes B := alpha * (A^T) * B, where A is m x m unit lower triangular
# (diagonal implicitly 1, entries on/above diagonal ignored) and B is m x n.
# Both matrices row-major. B is updated in place.
#
# GNU assembler, AT&T syntax, x86-64 System V, AVX/AVX2 (no FMA, no AVX-512).
#
# Algorithm (per row i, processed in increasing order):
#   Phase 1: B(i, :) *= alpha                    (unit diagonal term)
#   Phase 2: for k = i+1 .. m-1:
#              fac = alpha * A(k,i)
#              B(i, :) += fac * B(k, :)
# Because rows are processed top to bottom and B(k,:) for k > i is only
# read before it is ever written, all values used are the original ones.
#
# NOTE: the pointer to B(k,:) (rcx) is initialized ONCE, before the k loop,
# to &B(i+1,0); at the end of each k body it has advanced by exactly one
# row stride (8*n bytes), because it walks row i's range in lockstep with
# r8, which always finishes exactly at the row end r9. Hence for each k,
# rcx starts at &B(k,0) = r15 + (k-i)*8*n.

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    /* Prologue: save callee-saved registers. */
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Set up constants and register allocation.
       Entry: rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B.        */
    mov     %rdi, %r12          /* r12 = m                                  */
    mov     %rsi, %r13          /* r13 = n                                  */
    mov     %rdx, %rbp          /* rbp = A                                  */
    mov     %rcx, %rbx          /* rbx = B                                  */
    shl     $3, %rdi            /* rdi = 8*m   (byte row stride of A)       */
    shl     $3, %rsi            /* rsi = 8*n   (byte row stride of B)       */
    vbroadcastsd %xmm0, %ymm0   /* ymm0 = alpha (broadcast, kept forever)   */
    mov     %rbx, %r15          /* r15 = &B(0,0), current output row base   */
    xor     %r14, %r14          /* r14 = i, outer row index                 */

.Louter:
    /* r10 = &A(i+1, i) = A + ((i+1)*m + i)*8
       (first element of column i strictly below the diagonal)           */
    mov     %r14, %rax
    imul    %r12, %rax          /* rax = i*m                                */
    add     %r14, %rax          /* rax = i*m + i                            */
    add     %r12, %rax          /* rax = (i+1)*m + i                        */
    shl     $3, %rax
    lea     (%rbp, %rax), %r10

    /* ---------------- Phase 1: scale row i of B by alpha ------------- */
    lea     (%r15, %rsi), %r9   /* r9 = one-past-the-end of row i           */
    mov     %r15, %r8           /* r8 = walking pointer B(i,j)              */
    mov     %r9, %rax
    sub     $32, %rax           /* rax = last full 4-double block bound     */
.Lp1v:
    cmp     %rax, %r8
    ja      .Lp1t               /* vector part: 4 doubles at a time         */
    vmovupd (%r8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2 /* ymm2 = row * alpha                       */
    vmovupd %ymm2, (%r8)
    add     $32, %r8
    jmp     .Lp1v
.Lp1t:
    cmp     %r9, %r8
    jae     .Lp1d               /* scalar remainder: 0..3 doubles           */
    vmovsd  (%r8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8)
    add     $8, %r8
    jmp     .Lp1t
.Lp1d:

    /* ---------------- Phase 2: off-diagonal update ------------------- */
    /* r11 = number of k iterations + 1 = m - i; body runs m-1-i times.  */
    mov     %r12, %r11
    sub     %r14, %r11
    mov     %r9, %rcx           /* rcx = &B(i+1,0); gains one row (rsi)
                                   per k iteration automatically            */
    mov     %r9, %rax
    sub     $32, %rax           /* rax = last full 4-double block bound     */
.Lkloop:
    dec     %r11
    jz      .Lkdone

    /* fac = alpha * A(k,i), broadcast to all lanes                     */
    vmulsd  (%r10), %xmm0, %xmm1
    vbroadcastsd %xmm1, %ymm1

    /* Inner j loop: B(i,:) += fac * B(k,:)
       r8 walks row i from r15 to r9; rcx walks row k in lockstep,
       starting rsi bytes (one row) below r8.                           */
    mov     %r15, %r8           /* r8 = walking pointer B(i,j)              */
.Lv2:
    cmp     %rax, %r8
    ja      .Lt2                /* vector part: 4 doubles at a time         */
    vmovupd (%r8), %ymm3
    vmovupd (%rcx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2 /* ymm2 = fac * B(k,j..j+3)                 */
    vaddpd  %ymm2, %ymm3, %ymm3 /* ymm3 = B(i,j..j+3) + product             */
    vmovupd %ymm3, (%r8)
    add     $32, %r8
    add     $32, %rcx
    jmp     .Lv2
.Lt2:
    cmp     %r9, %r8
    jae     .Lknext             /* scalar remainder: 0..3 doubles           */
    vmovsd  (%rcx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r8)
    add     $8, %r8
    add     $8, %rcx
    jmp     .Lt2
.Lknext:
    add     %rdi, %r10          /* advance to A(k+1, i)                     */
    /* rcx now sits at &B(k+1,0): r8 finished exactly at r9, and rcx
       tracks r8 + rsi, so rcx = r9 + rsi = old base + 2*rsi.           */
    jmp     .Lkloop
.Lkdone:

    /* Advance to the next row of B and next i.                         */
    add     %rsi, %r15
    inc     %r14
    cmp     %r12, %r14
    jb      .Louter

    /* Epilogue.                                                        */
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
