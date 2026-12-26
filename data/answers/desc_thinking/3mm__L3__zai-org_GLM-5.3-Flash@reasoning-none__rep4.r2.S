/*
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 * G = (A*B) * (C*D)
 *   phase 1: E (ni x nj) = A (ni x nk) * B (nk x nj)
 *   phase 2: F (nj x nl) = C (nj x nm) * D (nm x nl)
 *   phase 3: G (ni x nl) = E (ni x nj) * F (nj x nl)
 *
 * Every product is evaluated row by row: the destination row is zeroed,
 * then for each contraction index k the row of the right operand scaled
 * by the left scalar is accumulated into it (an axpy over the row).  The
 * axpy processes 4 doubles per iteration with AVX; up to 3 remaining
 * elements of the row are handled scalar.  Note: ymm0 is filled only by
 * vbroadcastsd, never partially overwritten afterwards, so the packed
 * loop and the scalar tail both see the same factor (a partial xmm
 * reload would zero lanes).
 *
 * The row pointer of the right operand walks kk rows for every output
 * row, so it is reset to the matrix base at the start of each output
 * row (%r13 <- %rbp).  (Skipping that reset made the pointer run past
 * the right operand for output rows 1, 2, ..., corrupting every element
 * of G and eventually faulting on larger sizes.)
 *
 * All vector accesses are unaligned, so nothing has to be assumed about
 * the alignment of the matrices.
 *
 * Register use inside the kernel macro:
 *   %r8   number of output rows
 *   %r9   contraction length kk
 *   %r10  k counter (reset per row)
 *   %r11  dst row stride in bytes; also the right operand's row stride
 *         and therefore the length of one destination row
 *   %rdi  left operand row stride in bytes
 *   %rbx  dst base (current row)
 *   %r15  left operand base (current row)
 *   %r12  pointer to current left scalar
 *   %r13  pointer to current right row
 *   %rbp  base of the right operand (constant during a phase)
 *   %r14  end of current dst row
 *   scratch: %rax dst cursor, %rdx right row cursor, %rsi end of the
 *   32-byte blocks of the dst row (axpy), %rcx same limit for the
 *   zeroing pass, %ymm0 factor, %ymm2 product, %ymm4 zero, %xmm1 tail
 */

        .text
        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $96, %rsp

        /* save arguments; stack args begin at 16(%rbp) */
        mov     %rdi, 0(%rsp)           /* ni */
        mov     %rsi, 8(%rsp)           /* nj */
        mov     %rdx, 16(%rsp)          /* nk */
        mov     %rcx, 24(%rsp)          /* nl */
        mov     %r8, 32(%rsp)           /* nm */
        mov     %r9, 40(%rsp)           /* E  */
        mov     16(%rbp), %rax
        mov     %rax, 48(%rsp)          /* A  */
        mov     24(%rbp), %rax
        mov     %rax, 56(%rsp)          /* B  */
        mov     32(%rbp), %rax
        mov     %rax, 64(%rsp)          /* F  */
        mov     40(%rbp), %rax
        mov     %rax, 72(%rsp)          /* C  */
        mov     48(%rbp), %rax
        mov     %rax, 80(%rsp)          /* D  */
        mov     56(%rbp), %rax
        mov     %rax, 88(%rsp)          /* G  */

/*
 * Inlined kernel (macro, instantiated three times):
 *   dst = left * right, one output row at a time.
 */
.macro AXPROW
.Lrow\@:
        mov     %rbp, %r13              /* right operand: first row; the  */
                                        /* pointer walks kk rows per out- */
                                        /* put row and restarts here      */
        lea     (%rbx, %r11), %r14      /* end of current dst row     */
        mov     %r11, %rcx
        and     $-32, %rcx
        add     %rbx, %rcx              /* end of full 32 byte blocks */
        vxorpd  %ymm4, %ymm4, %ymm4
        mov     %rbx, %rax
.Lz4\@:
        cmp     %rcx, %rax
        jae     .Lzt\@
        vmovupd %ymm4, (%rax)
        add     $32, %rax
        jmp     .Lz4\@
.Lzt\@:
        cmp     %r14, %rax
        jae     .Lzd\@
        vmovsd  %xmm4, (%rax)
        add     $8, %rax
        jmp     .Lzt\@
.Lzd\@:
        mov     %r11, %rsi
        and     $-32, %rsi
        add     %rbx, %rsi              /* full block boundary        */
        mov     %r15, %r12              /* scalar pointer in left row */
        mov     %r9, %r10               /* k counter                  */
.Lk\@:
        vbroadcastsd (%r12), %ymm0
        mov     %rbx, %rax
        mov     %r13, %rdx
        cmp     %rsi, %rax
        je      .Lmt\@
.Lin\@:
        vmulpd  (%rdx), %ymm0, %ymm2
        vaddpd  (%rax), %ymm2, %ymm2
        vmovupd %ymm2, (%rax)
        add     $32, %rax
        add     $32, %rdx
        cmp     %rsi, %rax
        jb      .Lin\@
.Lmt\@:
        cmp     %r14, %rax
        jae     .Lkd\@
        vmovsd  (%rdx), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%rax), %xmm1, %xmm1
        vmovsd  %xmm1, (%rax)
        add     $8, %rax
        add     $8, %rdx
        jmp     .Lmt\@
.Lkd\@:
        add     $8, %r12
        add     %r11, %r13
        dec     %r10
        jnz     .Lk\@
        add     %r11, %rbx
        add     %rdi, %r15
        dec     %r8
        jnz     .Lrow\@
.endm

/*
 * phase 1: E = A * B   (rows ni, columns nj, contraction nk)
 */
        mov     0(%rsp), %r8            /* rows ni                    */
        mov     16(%rsp), %r9           /* kk: nk                     */
        mov     8(%rsp), %rax
        shl     $3, %rax
        mov     %rax, %r11              /* dst/right stride nj*8      */
        mov     16(%rsp), %rax
        shl     $3, %rax
        mov     %rax, %rdi              /* left stride nk*8           */
        mov     40(%rsp), %rbx          /* E                          */
        mov     48(%rsp), %r15          /* A                          */
        mov     56(%rsp), %rbp          /* B (right operand base)     */
        AXPROW

/*
 * phase 2: F = C * D   (rows nj, columns nl, contraction nm)
 */
        mov     8(%rsp), %r8            /* rows nj                    */
        mov     32(%rsp), %r9           /* kk: nm                     */
        mov     24(%rsp), %rax
        shl     $3, %rax
        mov     %rax, %r11              /* dst/right stride nl*8      */
        mov     32(%rsp), %rax
        shl     $3, %rax
        mov     %rax, %rdi              /* left stride nm*8           */
        mov     64(%rsp), %rbx          /* F                          */
        mov     72(%rsp), %r15          /* C                          */
        mov     80(%rsp), %rbp          /* D (right operand base)     */
        AXPROW

/*
 * phase 3: G = E * F   (rows ni, columns nl, contraction nj)
 */
        mov     0(%rsp), %r8            /* rows ni                    */
        mov     8(%rsp), %r9            /* kk: nj                     */
        mov     24(%rsp), %rax
        shl     $3, %rax
        mov     %rax, %r11              /* dst/right stride nl*8      */
        mov     8(%rsp), %rax
        shl     $3, %rax
        mov     %rax, %rdi              /* left stride nj*8           */
        mov     88(%rsp), %rbx          /* G                          */
        mov     40(%rsp), %r15          /* E                          */
        mov     64(%rsp), %rbp          /* F (right operand base)     */
        AXPROW

        vzeroupper
        add     $96, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
