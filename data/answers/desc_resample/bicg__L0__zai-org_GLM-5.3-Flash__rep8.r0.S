# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# for (long i = 0; i < m; i++) s[i] = 0.0;
# for (long i = 0; i < n; i++) {
#     q[i] = 0.0;
#     for (long j = 0; j < m; j++) {
#         s[j] += r[i] * A[i*m + j];
#         q[i] += A[i*m + j] * p[j];
#     }
# }
#
# Geometry: A is n x m row-major.
#
# Notes on floating-point ordering (to match the reference bit-for-bit):
#  - s[j] is updated exactly once per outer iteration i; vectorizing the
#    inner loop across j therefore does not change the order of the
#    additions applied to any individual s[j] (they still occur in
#    increasing i, one add per i).
#  - q[i] accumulates over j, so it is kept as an exact scalar
#    left-to-right sum (addsd) to preserve the summation order.

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        # Load arguments
        # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
        # stack arg 7 = r  (at 8(%rsp) on entry -> 56(%rsp) after 6 pushes)
        mov     %rdi, %rbx          # rbx = m
        mov     %rsi, %r12          # r12 = n (outer loop counter)
        mov     %rdx, %r13          # r13 = A (kept for reference)
        mov     %rcx, %r14          # r14 = s
        mov     %r8,  %r15          # r15 = q (current element)
        mov     %r9,  %rbp          # rbp = p
        mov     56(%rsp), %r10      # r10 = r (current element)

        # ---- s[0..m-1] = 0.0 --------------------------------------------
        vxorpd  %ymm0, %ymm0, %ymm0     # zeros (8 doubles)
        xor     %ecx, %ecx              # j = 0
.zl8:
        mov     %rbx, %rax
        sub     %rcx, %rax              # remaining = m - j
        cmp     $8, %rax
        jl      .zrem
        vmovups %ymm0, (%r14,%rcx,8)
        add     $8, %rcx
        jmp     .zl8
.zrem:
        cmp     %rbx, %rcx
        jge     .zdone
        vmovsd  %xmm0, (%r14,%rcx,8)    # store one 0.0
        inc     %rcx
        jmp     .zrem
.zdone:

        # ---- main loop over i --------------------------------------------
        mov     %r13, %r11              # r11 = current A row base (A + i*m)
.i_loop:
        # rbc = { r[i], r[i], r[i], r[i] }
        vbroadcastsd (%r10), %ymm3

        # --- s[j] += r[i] * A[i*m + j] for all j (vectorized, 8-wide) ---
        xor     %ecx, %ecx              # j = 0
.sl8:
        mov     %rbx, %rax
        sub     %rcx, %rax              # remaining = m - j
        cmp     $8, %rax
        jl      .srem
        vmovups (%r11,%rcx,8), %ymm1    # A row chunk
        vmulpd  %ymm3, %ymm1, %ymm1     # r[i] * A[..j..]
        vaddpd  (%r14,%rcx,8), %ymm1, %ymm1   # += s[j..]
        vmovups %ymm1, (%r14,%rcx,8)
        add     $8, %rcx
        jmp     .sl8
.srem:
        cmp     %rbx, %rcx
        jge     .sdone
        vmovsd  (%r11,%rcx,8), %xmm1    # A[i*m + j]
        mulsd   (%r10), %xmm1           # * r[i]
        addsd   (%r14,%rcx,8), %xmm1    # + s[j]
        vmovsd  %xmm1, (%r14,%rcx,8)
        inc     %rcx
        jmp     .srem
.sdone:

        # --- q[i] = sum_j A[i*m + j] * p[j]  (exact sequential order) ---
        vxorpd  %xmm2, %xmm2, %xmm2     # acc = 0.0
        xor     %ecx, %ecx              # j = 0
.q_loop:
        cmp     %rbx, %rcx
        jge     .qdone
        vmovsd  (%r11,%rcx,8), %xmm1    # A[i*m + j]
        mulsd   (%rbp,%rcx,8), %xmm1    # * p[j]
        addsd   %xmm1, %xmm2            # accumulate in j order
        inc     %rcx
        jmp     .q_loop
.qdone:
        vmovsd  %xmm2, (%r15)           # q[i] = acc

        # advance q, r, and the A row base pointer
        add     $8, %r15                # q++
        add     $8, %r10                # r++
        lea     (%r11,%rbx,8), %r11     # row += m (elements) -> m*8 bytes

        dec     %r12
        jnz     .i_loop

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   bicg, . - bicg
