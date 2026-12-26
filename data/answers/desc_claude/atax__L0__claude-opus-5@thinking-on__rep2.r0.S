/* atax: y = A^T * (A * x)   (call-id: 379479)
 *
 *   void atax(long m, long n, const double *A, const double *x,
 *             double *y, double *tmp)
 *
 * rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 */

        .text
        .globl  atax
        .type   atax, @function
        .p2align 4
atax:
        push    %rbx
        push    %r12
        push    %r13

        test    %rdi, %rdi
        jle     .Ldone
        test    %rsi, %rsi
        jle     .Ldone

        /* ---- byte-length constants ---------------------------------- */
        mov     %rsi, %r10
        shl     $3, %r10                /* r10 = n*8            (row stride) */
        mov     %r10, %r12
        and     $-64, %r12              /* r12 = bytes for 8-wide loop       */
        mov     %r10, %r13
        and     $-32, %r13              /* r13 = bytes for 4-wide loop       */

        /* ---- y[0..n-1] = 0.0 ---------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        xor     %rax, %rax
        cmp     %r13, %rax
        jge     .Lzero_tail
.Lzero_vec:
        vmovupd %ymm0, (%r8,%rax)
        add     $32, %rax
        cmp     %r13, %rax
        jl      .Lzero_vec
.Lzero_tail:
        cmp     %r10, %rax
        jge     .Lzero_done
.Lzero_s:
        vmovsd  %xmm0, (%r8,%rax)
        add     $8, %rax
        cmp     %r10, %rax
        jl      .Lzero_s
.Lzero_done:

        mov     %rdi, %r11              /* remaining rows */
        xor     %rbx, %rbx              /* row index i    */

        .p2align 4
.Lrow:
        /* ============ pass 1: dot = sum_j A[i][j]*x[j] ================ */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        xor     %rax, %rax

        cmp     %r12, %rax
        jge     .Lp1_4
        .p2align 4
.Lp1_8:
        vmovupd (%rdx,%rax), %ymm2
        vmovupd 32(%rdx,%rax), %ymm3
        vmulpd  (%rcx,%rax), %ymm2, %ymm2
        vmulpd  32(%rcx,%rax), %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        add     $64, %rax
        cmp     %r12, %rax
        jl      .Lp1_8
.Lp1_4:
        vaddpd  %ymm1, %ymm0, %ymm0
        cmp     %r13, %rax
        jge     .Lp1_hsum               /* at most one 4-wide step left */
        vmovupd (%rdx,%rax), %ymm2
        vmulpd  (%rcx,%rax), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        add     $32, %rax
.Lp1_hsum:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

        cmp     %r10, %rax
        jge     .Lp1_done
.Lp1_s:
        vmovsd  (%rdx,%rax), %xmm2
        vmulsd  (%rcx,%rax), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        add     $8, %rax
        cmp     %r10, %rax
        jl      .Lp1_s
.Lp1_done:
        vmovsd  %xmm0, (%r9,%rbx,8)     /* tmp[i] = dot */
        vbroadcastsd %xmm0, %ymm4

        /* ============ pass 2: y[j] += A[i][j]*tmp[i] ================== */
        xor     %rax, %rax
        cmp     %r12, %rax
        jge     .Lp2_4
        .p2align 4
.Lp2_8:
        vmovupd (%rdx,%rax), %ymm2
        vmovupd 32(%rdx,%rax), %ymm3
        vmulpd  %ymm4, %ymm2, %ymm2
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  (%r8,%rax), %ymm2, %ymm2
        vaddpd  32(%r8,%rax), %ymm3, %ymm3
        vmovupd %ymm2, (%r8,%rax)
        vmovupd %ymm3, 32(%r8,%rax)
        add     $64, %rax
        cmp     %r12, %rax
        jl      .Lp2_8
.Lp2_4:
        cmp     %r13, %rax
        jge     .Lp2_tail               /* at most one 4-wide step left */
        vmovupd (%rdx,%rax), %ymm2
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  (%r8,%rax), %ymm2, %ymm2
        vmovupd %ymm2, (%r8,%rax)
        add     $32, %rax
.Lp2_tail:
        cmp     %r10, %rax
        jge     .Lrow_next
.Lp2_s:
        vmovsd  (%rdx,%rax), %xmm2
        vmulsd  %xmm4, %xmm2, %xmm2
        vaddsd  (%r8,%rax), %xmm2, %xmm2
        vmovsd  %xmm2, (%r8,%rax)
        add     $8, %rax
        cmp     %r10, %rax
        jl      .Lp2_s

.Lrow_next:
        add     %r10, %rdx              /* next row */
        inc     %rbx
        dec     %r11
        jnz     .Lrow

.Ldone:
        vzeroupper
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
