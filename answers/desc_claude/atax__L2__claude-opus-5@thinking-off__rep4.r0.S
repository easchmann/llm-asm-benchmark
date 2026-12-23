/* call-id: 647379 */
/* void atax(long m, long n, const double *A, const double *x,
             double *y, double *tmp)
 *   tmp = A * x        (length m)
 *   y   = A^T * tmp    (length n)
 *
 * rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 */

        .text
        .globl  atax
        .type   atax, @function
        .align  16
atax:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* Guard against non-positive sizes (spec says >=1, but be safe). */
        test    %rdi, %rdi
        jle     .Ldone
        test    %rsi, %rsi
        jle     .Ldone

        mov     %rdi, %r10          /* r10 = m */
        mov     %rsi, %r11          /* r11 = n */
        mov     %rdx, %r12          /* r12 = A base */
        mov     %rcx, %r13          /* r13 = x */
        mov     %r8,  %r14          /* r14 = y */
        mov     %r9,  %r15          /* r15 = tmp */

        /* ------------------------------------------------------------
         * Phase 0: zero y[0..n-1]
         * ------------------------------------------------------------ */
        vxorpd  %ymm0, %ymm0, %ymm0
        xor     %rax, %rax
        mov     %r11, %rbx
        and     $-4, %rbx           /* rbx = n & ~3 */
        jmp     .Lzchk
        .align  16
.Lzloop:
        vmovupd %ymm0, (%r14,%rax,8)
        add     $4, %rax
.Lzchk:
        cmp     %rbx, %rax
        jl      .Lzloop
        /* tail */
        jmp     .Lztchk
.Lztloop:
        vmovsd  %xmm0, (%r14,%rax,8)
        add     $1, %rax
.Lztchk:
        cmp     %r11, %rax
        jl      .Lztloop

        /* ------------------------------------------------------------
         * Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]
         * ------------------------------------------------------------ */
        xor     %rbx, %rbx          /* rbx = i */
        mov     %r12, %rdx          /* rdx = row pointer = A + i*n */

        mov     %r11, %rcx
        and     $-16, %rcx          /* rcx = n & ~15  (unroll-by-16 bound) */
        mov     %r11, %r9
        and     $-4,  %r9           /* r9  = n & ~3   (unroll-by-4 bound) */

        .align  16
.Lrow:
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        xor     %rax, %rax          /* j */

        cmp     %rcx, %rax
        jge     .Lr4chk
        .align  16
.Lr16:
        vmovupd (%rdx,%rax,8),    %ymm4
        vmovupd 32(%rdx,%rax,8),  %ymm5
        vmovupd 64(%rdx,%rax,8),  %ymm6
        vmovupd 96(%rdx,%rax,8),  %ymm7
        vmulpd  (%r13,%rax,8),    %ymm4, %ymm4
        vmulpd  32(%r13,%rax,8),  %ymm5, %ymm5
        vmulpd  64(%r13,%rax,8),  %ymm6, %ymm6
        vmulpd  96(%r13,%rax,8),  %ymm7, %ymm7
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        add     $16, %rax
        cmp     %rcx, %rax
        jl      .Lr16

.Lr4chk:
        cmp     %r9, %rax
        jge     .Lrcomb
        .align  16
.Lr4:
        vmovupd (%rdx,%rax,8), %ymm4
        vmulpd  (%r13,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        add     $4, %rax
        cmp     %r9, %rax
        jl      .Lr4

.Lrcomb:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0   /* xmm0 = horizontal sum */

        /* scalar tail over j */
        cmp     %r11, %rax
        jge     .Lrstore
        .align  16
.Lr1:
        vmovsd  (%rdx,%rax,8), %xmm4
        vmulsd  (%r13,%rax,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        add     $1, %rax
        cmp     %r11, %rax
        jl      .Lr1

.Lrstore:
        vmovsd  %xmm0, (%r15,%rbx,8)      /* tmp[i] */

        lea     (%rdx,%r11,8), %rdx       /* advance row pointer by n */
        add     $1, %rbx
        cmp     %r10, %rbx
        jl      .Lrow

        /* ------------------------------------------------------------
         * Phase 2: y[j] += A[i*n+j] * tmp[i]
         * ------------------------------------------------------------ */
        xor     %rbx, %rbx          /* i */
        mov     %r12, %rdx          /* row pointer */

        .align  16
.Lrow2:
        vbroadcastsd (%r15,%rbx,8), %ymm7   /* t = tmp[i] */
        xor     %rax, %rax

        cmp     %rcx, %rax
        jge     .Lc4chk
        .align  16
.Lc16:
        vmovupd (%rdx,%rax,8),   %ymm0
        vmovupd 32(%rdx,%rax,8), %ymm1
        vmovupd 64(%rdx,%rax,8), %ymm2
        vmovupd 96(%rdx,%rax,8), %ymm3
        vmulpd  %ymm7, %ymm0, %ymm0
        vmulpd  %ymm7, %ymm1, %ymm1
        vmulpd  %ymm7, %ymm2, %ymm2
        vmulpd  %ymm7, %ymm3, %ymm3
        vaddpd  (%r14,%rax,8),   %ymm0, %ymm0
        vaddpd  32(%r14,%rax,8), %ymm1, %ymm1
        vaddpd  64(%r14,%rax,8), %ymm2, %ymm2
        vaddpd  96(%r14,%rax,8), %ymm3, %ymm3
        vmovupd %ymm0, (%r14,%rax,8)
        vmovupd %ymm1, 32(%r14,%rax,8)
        vmovupd %ymm2, 64(%r14,%rax,8)
        vmovupd %ymm3, 96(%r14,%rax,8)
        add     $16, %rax
        cmp     %rcx, %rax
        jl      .Lc16

.Lc4chk:
        cmp     %r9, %rax
        jge     .Lc1chk
        .align  16
.Lc4:
        vmovupd (%rdx,%rax,8), %ymm0
        vmulpd  %ymm7, %ymm0, %ymm0
        vaddpd  (%r14,%rax,8), %ymm0, %ymm0
        vmovupd %ymm0, (%r14,%rax,8)
        add     $4, %rax
        cmp     %r9, %rax
        jl      .Lc4

.Lc1chk:
        cmp     %r11, %rax
        jge     .Lrow2next
        .align  16
.Lc1:
        vmovsd  (%rdx,%rax,8), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vaddsd  (%r14,%rax,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r14,%rax,8)
        add     $1, %rax
        cmp     %r11, %rax
        jl      .Lc1

.Lrow2next:
        lea     (%rdx,%r11,8), %rdx
        add     $1, %rbx
        cmp     %r10, %rbx
        jl      .Lrow2

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   atax, .-atax
        .section .note.GNU-stack,"",@progbits
