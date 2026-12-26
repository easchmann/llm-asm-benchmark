/* cg.S - conjugate gradient for the 7-point Laplacian with zero Dirichlet
 * boundary on an nx x ny x nz grid.
 *
 * double cg(long nx, long ny, long nz, long iters,
 *           const double *b, double *x, double *work);
 *
 * work is split into r = work[0..N), p = work[N..2N), q = work[2N..3N),
 * where N = nx*ny*nz. Uses only SSE2 scalar double instructions.
 * Make no calls to other functions.
 *
 * Note: if rr = r^T r becomes exactly zero, the iteration stops early;
 * further steps would be no-ops and this avoids 0/0.
 */

        .section .rodata
        .align  8
six:    .double 6.0

        .text
        .globl  cg
        .type   cg, @function

/* APPLY_A: dst = A * src
 * Inputs : r8 = src base, r9 = dst base, r10 = nx, r11 = ny,
 *          rdi = nz, r13 = ny*nz
 * Clobbers: rax, rbx, rcx, rdx, rsi, r12, r15, xmm0-xmm2
 */
        .macro  APPLY_A
        xor     %eax, %eax
.Li\@:
        cmp     %r10, %rax
        jge     .Ldone\@
        xor     %ecx, %ecx
.Lj\@:
        cmp     %r11, %rcx
        jge     .Linext\@
        mov     %rax, %rsi
        imul    %r11, %rsi
        add     %rcx, %rsi
        imul    %rdi, %rsi              /* rsi = (i*ny + j)*nz */
        xor     %edx, %edx
.Lk\@:
        cmp     %rdi, %rdx
        jge     .Ljnext\@
        lea     (%rsi,%rdx), %r12      /* r12 = idx */
        movsd   (%r8,%r12,8), %xmm0
        mulsd   six(%rip), %xmm0       /* xmm0 = 6*u */
        xorpd   %xmm1, %xmm1           /* xmm1 = sum of neighbours */

        /* i-1 */
        test    %rax, %rax
        jz      .Lsk1\@
        mov     %r12, %r15
        sub     %r13, %r15
        addsd   (%r8,%r15,8), %xmm1
.Lsk1\@:
        /* i+1 */
        lea     1(%rax), %rbx
        cmp     %r10, %rbx
        jge     .Lsk2\@
        mov     %r12, %r15
        add     %r13, %r15
        addsd   (%r8,%r15,8), %xmm1
.Lsk2\@:
        /* j-1 */
        test    %rcx, %rcx
        jz      .Lsk3\@
        mov     %r12, %r15
        sub     %rdi, %r15
        addsd   (%r8,%r15,8), %xmm1
.Lsk3\@:
        /* j+1 */
        lea     1(%rcx), %rbx
        cmp     %r11, %rbx
        jge     .Lsk4\@
        mov     %r12, %r15
        add     %rdi, %r15
        addsd   (%r8,%r15,8), %xmm1
.Lsk4\@:
        /* k-1 */
        test    %rdx, %rdx
        jz      .Lsk5\@
        lea     -1(%r12), %r15
        addsd   (%r8,%r15,8), %xmm1
.Lsk5\@:
        /* k+1 */
        lea     1(%rdx), %rbx
        cmp     %rdi, %rbx
        jge     .Lsk6\@
        lea     1(%r12), %r15
        addsd   (%r8,%r15,8), %xmm1
.Lsk6\@:
        subsd   %xmm1, %xmm0           /* 6u - sum */
        movsd   %xmm0, (%r9,%r12,8)
        inc     %rdx
        jmp     .Lk\@
.Ljnext\@:
        inc     %rcx
        jmp     .Lj\@
.Linext\@:
        inc     %rax
        jmp     .Li\@
.Ldone\@:
        .endm

cg:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $96, %rsp

        /* locals:
         *   0 nx, 8 ny, 16 nz, 24 iters (remaining), 32 b, 40 x,
         *   48 r, 56 p, 64 q, 72 N, 80 rr
         */
        mov     %rdi, 0(%rsp)
        mov     %rsi, 8(%rsp)
        mov     %rdx, 16(%rsp)
        mov     %rcx, 24(%rsp)
        mov     %r8, 32(%rsp)
        mov     %r9, 40(%rsp)

        /* work pointer is the 7th argument: 8(%rsp) at entry,
         * now at 8 + 48 + 96 = 152(%rsp) */
        mov     152(%rsp), %rdx        /* work */

        mov     0(%rsp), %rax
        imul    8(%rsp), %rax
        imul    16(%rsp), %rax         /* N */
        mov     %rax, 72(%rsp)

        mov     %rdx, 48(%rsp)         /* r = work */
        lea     (%rdx,%rax,8), %rcx
        mov     %rcx, 56(%rsp)         /* p = work + N */
        lea     (%rcx,%rax,8), %rcx
        mov     %rcx, 64(%rsp)         /* q = work + 2N */

        /* r = A x */
        mov     40(%rsp), %r8
        mov     48(%rsp), %r9
        mov     0(%rsp), %r10
        mov     8(%rsp), %r11
        mov     16(%rsp), %rdi
        mov     %r11, %r13
        imul    %rdi, %r13
        APPLY_A

        /* r = b - r */
        mov     72(%rsp), %r14         /* N */
        mov     32(%rsp), %rsi         /* b */
        mov     48(%rsp), %rbx         /* r */
        xor     %r12d, %r12d
.Lcg_br:
        cmp     %r14, %r12
        jge     .Lcg_br_done
        movsd   (%rsi,%r12,8), %xmm0
        subsd   (%rbx,%r12,8), %xmm0
        movsd   %xmm0, (%rbx,%r12,8)
        inc     %r12
        jmp     .Lcg_br
.Lcg_br_done:

        /* p = r, rr = r^T r */
        mov     56(%rsp), %rdi         /* p */
        xorpd   %xmm2, %xmm2
        xor     %r12d, %r12d
.Lcg_init:
        cmp     %r14, %r12
        jge     .Lcg_init_done
        movsd   (%rbx,%r12,8), %xmm0
        movsd   %xmm0, (%rdi,%r12,8)
        mulsd   %xmm0, %xmm0
        addsd   %xmm0, %xmm2
        inc     %r12
        jmp     .Lcg_init
.Lcg_init_done:
        movsd   %xmm2, 80(%rsp)

        /* main CG loop */
.Lcg_main:
        cmpq    $0, 24(%rsp)
        jle     .Lcg_finish
        movsd   80(%rsp), %xmm0
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        je      .Lcg_finish            /* rr == 0: already converged */

        /* q = A p */
        mov     56(%rsp), %r8
        mov     64(%rsp), %r9
        mov     0(%rsp), %r10
        mov     8(%rsp), %r11
        mov     16(%rsp), %rdi
        mov     %r11, %r13
        imul    %rdi, %r13
        APPLY_A

        /* pq = p^T q */
        mov     56(%rsp), %rsi         /* p */
        mov     64(%rsp), %rbx         /* q */
        mov     72(%rsp), %r14         /* N */
        xorpd   %xmm3, %xmm3
        xor     %r12d, %r12d
.Lcg_pq:
        cmp     %r14, %r12
        jge     .Lcg_pq_done
        movsd   (%rsi,%r12,8), %xmm0
        mulsd   (%rbx,%r12,8), %xmm0
        addsd   %xmm0, %xmm3
        inc     %r12
        jmp     .Lcg_pq
.Lcg_pq_done:

        /* alpha = rr / pq  (in xmm4) */
        movsd   80(%rsp), %xmm4
        divsd   %xmm3, %xmm4

        /* x += alpha p; r -= alpha q; rrnew = r^T r (in xmm5) */
        mov     56(%rsp), %rsi         /* p */
        mov     64(%rsp), %rbx         /* q */
        mov     40(%rsp), %rdi         /* x */
        mov     48(%rsp), %r8          /* r */
        xorpd   %xmm5, %xmm5
        xor     %r12d, %r12d
.Lcg_upd:
        cmp     %r14, %r12
        jge     .Lcg_upd_done
        movsd   (%rsi,%r12,8), %xmm0
        mulsd   %xmm4, %xmm0
        addsd   (%rdi,%r12,8), %xmm0
        movsd   %xmm0, (%rdi,%r12,8)

        movsd   (%rbx,%r12,8), %xmm1
        mulsd   %xmm4, %xmm1
        movsd   (%r8,%r12,8), %xmm6
        subsd   %xmm1, %xmm6
        movsd   %xmm6, (%r8,%r12,8)
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        inc     %r12
        jmp     .Lcg_upd
.Lcg_upd_done:

        /* beta = rrnew / rr (in xmm1); rr = rrnew */
        movsd   80(%rsp), %xmm0
        movapd  %xmm5, %xmm1
        divsd   %xmm0, %xmm1
        movsd   %xmm5, 80(%rsp)

        /* p = r + beta p */
        mov     56(%rsp), %rsi
        mov     48(%rsp), %r8
        mov     72(%rsp), %r14
        xor     %r12d, %r12d
.Lcg_pupd:
        cmp     %r14, %r12
        jge     .Lcg_pupd_done
        movsd   (%rsi,%r12,8), %xmm0
        mulsd   %xmm1, %xmm0
        addsd   (%r8,%r12,8), %xmm0
        movsd   %xmm0, (%rsi,%r12,8)
        inc     %r12
        jmp     .Lcg_pupd
.Lcg_pupd_done:

        decq    24(%rsp)
        jmp     .Lcg_main

.Lcg_finish:
        movsd   80(%rsp), %xmm0        /* return r^T r */
        add     $96, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   cg, .-cg

        .section .note.GNU-stack,"",@progbits
