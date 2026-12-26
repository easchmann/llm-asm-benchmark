/* atax: y = A^T * (A * x)
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 * rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
 */
        .text
        .globl  atax
        .type   atax, @function
atax:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* ---- zero y[0..n-1] ---- */
        vxorpd  %xmm0, %xmm0, %xmm0
        xor     %rax, %rax
        mov     %rsi, %r10
        and     $-4, %r10            /* n & ~3 */
        test    %r10, %r10
        jle     .Lzero_tail
.Lzero_loop4:
        vmovupd %ymm0, (%r8,%rax,8)
        add     $4, %rax
        cmp     %r10, %rax
        jl      .Lzero_loop4
.Lzero_tail:
        cmp     %rsi, %rax
        jge     .Lzero_done
.Lzero_tail_loop:
        vmovsd  %xmm0, (%r8,%rax,8)
        add     $1, %rax
        cmp     %rsi, %rax
        jl      .Lzero_tail_loop
.Lzero_done:

        /* r11 = row byte stride = n*8 */
        mov     %rsi, %r11
        shl     $3, %r11

        /* r12 = &A[i][0], starts at A */
        mov     %rdx, %r12
        /* rbx = i = 0 */
        xor     %rbx, %rbx

        /* r13 = n & ~15  (unroll-4x4 limit for dot/axpy) */
        mov     %rsi, %r13
        and     $-16, %r13
        /* r14 = n & ~3 */
        mov     %rsi, %r14
        and     $-4, %r14

.Lrow_loop:
        cmp     %rdi, %rbx
        jge     .Ldone

        /* ================= phase 1: s = dot(A[i], x) ================= */
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4

        xor     %rax, %rax
        cmp     %r13, %rax
        jge     .Ldot4

.Ldot16:
        vmovupd (%r12,%rax,8), %ymm5
        vmovupd 32(%r12,%rax,8), %ymm6
        vmovupd 64(%r12,%rax,8), %ymm7
        vmovupd 96(%r12,%rax,8), %ymm8
        vmulpd  (%rcx,%rax,8), %ymm5, %ymm5
        vmulpd  32(%rcx,%rax,8), %ymm6, %ymm6
        vmulpd  64(%rcx,%rax,8), %ymm7, %ymm7
        vmulpd  96(%rcx,%rax,8), %ymm8, %ymm8
        vaddpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm6, %ymm2, %ymm2
        vaddpd  %ymm7, %ymm3, %ymm3
        vaddpd  %ymm8, %ymm4, %ymm4
        add     $16, %rax
        cmp     %r13, %rax
        jl      .Ldot16

.Ldot4:
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1

        cmp     %r14, %rax
        jge     .Ldot_reduce
.Ldot4_loop:
        vmovupd (%r12,%rax,8), %ymm5
        vmulpd  (%rcx,%rax,8), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        add     $4, %rax
        cmp     %r14, %rax
        jl      .Ldot4_loop

.Ldot_reduce:
        /* horizontal sum of ymm1 -> xmm0 */
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm0

        /* scalar tail */
        cmp     %rsi, %rax
        jge     .Ldot_store
.Ldot_tail:
        vmovsd  (%r12,%rax,8), %xmm5
        vmulsd  (%rcx,%rax,8), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        add     $1, %rax
        cmp     %rsi, %rax
        jl      .Ldot_tail

.Ldot_store:
        vmovsd  %xmm0, (%r9,%rbx,8)

        /* ============ phase 2: y[0..n-1] += s * A[i][0..n-1] ============ */
        vbroadcastsd %xmm0, %ymm15

        xor     %rax, %rax
        cmp     %r13, %rax
        jge     .Lax4

.Lax16:
        vmovupd (%r12,%rax,8), %ymm5
        vmovupd 32(%r12,%rax,8), %ymm6
        vmovupd 64(%r12,%rax,8), %ymm7
        vmovupd 96(%r12,%rax,8), %ymm8
        vmulpd  %ymm15, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm6, %ymm6
        vmulpd  %ymm15, %ymm7, %ymm7
        vmulpd  %ymm15, %ymm8, %ymm8
        vaddpd  (%r8,%rax,8), %ymm5, %ymm5
        vaddpd  32(%r8,%rax,8), %ymm6, %ymm6
        vaddpd  64(%r8,%rax,8), %ymm7, %ymm7
        vaddpd  96(%r8,%rax,8), %ymm8, %ymm8
        vmovupd %ymm5, (%r8,%rax,8)
        vmovupd %ymm6, 32(%r8,%rax,8)
        vmovupd %ymm7, 64(%r8,%rax,8)
        vmovupd %ymm8, 96(%r8,%rax,8)
        add     $16, %rax
        cmp     %r13, %rax
        jl      .Lax16

.Lax4:
        cmp     %r14, %rax
        jge     .Lax_tail_chk
.Lax4_loop:
        vmovupd (%r12,%rax,8), %ymm5
        vmulpd  %ymm15, %ymm5, %ymm5
        vaddpd  (%r8,%rax,8), %ymm5, %ymm5
        vmovupd %ymm5, (%r8,%rax,8)
        add     $4, %rax
        cmp     %r14, %rax
        jl      .Lax4_loop

.Lax_tail_chk:
        cmp     %rsi, %rax
        jge     .Lrow_next
.Lax_tail:
        vmovsd  (%r12,%rax,8), %xmm5
        vmulsd  %xmm0, %xmm5, %xmm5
        vaddsd  (%r8,%rax,8), %xmm5, %xmm5
        vmovsd  %xmm5, (%r8,%rax,8)
        add     $1, %rax
        cmp     %rsi, %rax
        jl      .Lax_tail

.Lrow_next:
        add     %r11, %r12
        add     $1, %rbx
        jmp     .Lrow_loop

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
