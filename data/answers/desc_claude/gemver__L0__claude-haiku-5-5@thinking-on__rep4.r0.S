# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV AMD64 ABI:
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = u1, rcx = v1,
#   r8 = u2, r9 = v2, stack: w, x, y, z
#
# Register use (callee-saved registers are pushed and restored):
#   r12 = n, r13 = A, r14 = x, r15 = w, rbx = y, rbp = z
#   ymm14 / xmm14 = alpha (broadcast), ymm15 / xmm15 = beta (broadcast)
#
# Floating-point operations are performed in the same order as the C
# reference (no FMA), so results match the reference bit-for-bit.

        .text
        .globl  gemver
        .type   gemver, @function

gemver:
        test    %rdi, %rdi
        jle     .Lret

        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12              # n
        mov     %rsi, %r13              # A
        mov     56(%rsp), %r15          # w
        mov     64(%rsp), %r14          # x
        mov     72(%rsp), %rbx          # y
        mov     80(%rsp), %rbp          # z

        vbroadcastsd %xmm0, %ymm14      # alpha
        vbroadcastsd %xmm1, %ymm15      # beta

# ---------------------------------------------------------------
# Phase 1: A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
# ---------------------------------------------------------------
        xor     %eax, %eax              # i = 0
.L1_i:
        cmp     %r12, %rax
        jge     .L1_end
        vbroadcastsd (%rdx,%rax,8), %ymm0   # u1[i]
        vbroadcastsd (%r8,%rax,8), %ymm1    # u2[i]
        mov     %rax, %r10
        imul    %r12, %r10
        lea     (%r13,%r10,8), %rdi     # &A[i*n]
        xor     %r11d, %r11d            # j = 0

.L1_j4:
        lea     4(%r11), %rsi
        cmp     %r12, %rsi
        jg      .L1_jtail
        vmovupd (%rdi,%r11,8), %ymm2    # A[i][j..j+3]
        vmovupd (%rcx,%r11,8), %ymm3    # v1[j..j+3]
        vmovupd (%r9,%r11,8), %ymm4     # v2[j..j+3]
        vmulpd  %ymm0, %ymm3, %ymm3     # u1[i]*v1[j]
        vaddpd  %ymm3, %ymm2, %ymm2     # A + u1*v1
        vmulpd  %ymm1, %ymm4, %ymm4     # u2[i]*v2[j]
        vaddpd  %ymm4, %ymm2, %ymm2     # + u2*v2
        vmovupd %ymm2, (%rdi,%r11,8)
        add     $4, %r11
        jmp     .L1_j4

.L1_jtail:
        cmp     %r12, %r11
        jge     .L1_jend
        vmovsd  (%rdi,%r11,8), %xmm2    # A[i][j]
        vmovsd  (%rcx,%r11,8), %xmm3    # v1[j]
        vmulsd  %xmm0, %xmm3, %xmm3     # u1[i]*v1[j]
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  (%r9,%r11,8), %xmm4     # v2[j]
        vmulsd  %xmm1, %xmm4, %xmm4     # u2[i]*v2[j]
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdi,%r11,8)
        inc     %r11
        jmp     .L1_jtail

.L1_jend:
        inc     %rax
        jmp     .L1_i
.L1_end:

# ---------------------------------------------------------------
# Phase 2: x[i] = x[i] + beta*A[j][i]*y[j]   (j outer, i inner)
# ---------------------------------------------------------------
        xor     %eax, %eax              # j = 0
.L2_j:
        cmp     %r12, %rax
        jge     .L2_end
        vbroadcastsd (%rbx,%rax,8), %ymm0   # y[j] (vector)
        vmovsd  (%rbx,%rax,8), %xmm1        # y[j] (scalar)
        mov     %rax, %r10
        imul    %r12, %r10
        lea     (%r13,%r10,8), %rdi     # &A[j*n]
        xor     %r11d, %r11d            # i = 0

.L2_i4:
        lea     4(%r11), %rsi
        cmp     %r12, %rsi
        jg      .L2_itail
        vmovupd (%rdi,%r11,8), %ymm2    # A[j][i..i+3]
        vmulpd  %ymm15, %ymm2, %ymm2    # beta*A
        vmulpd  %ymm0, %ymm2, %ymm2     # (beta*A)*y[j]
        vmovupd (%r14,%r11,8), %ymm3    # x[i..i+3]
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%r14,%r11,8)
        add     $4, %r11
        jmp     .L2_i4

.L2_itail:
        cmp     %r12, %r11
        jge     .L2_iend
        vmovsd  (%rdi,%r11,8), %xmm2    # A[j][i]
        vmulsd  %xmm15, %xmm2, %xmm2    # beta*A
        vmulsd  %xmm1, %xmm2, %xmm2     # (beta*A)*y[j]
        vmovsd  (%r14,%r11,8), %xmm3    # x[i]
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r14,%r11,8)
        inc     %r11
        jmp     .L2_itail

.L2_iend:
        inc     %rax
        jmp     .L2_j
.L2_end:

# ---------------------------------------------------------------
# Phase 3: x[i] = x[i] + z[i]
# ---------------------------------------------------------------
        xor     %eax, %eax
.L3_i:
        cmp     %r12, %rax
        jge     .L3_end
        vmovsd  (%r14,%rax,8), %xmm0    # x[i]
        vaddsd  (%rbp,%rax,8), %xmm0, %xmm0   # + z[i]
        vmovsd  %xmm0, (%r14,%rax,8)
        inc     %rax
        jmp     .L3_i
.L3_end:

# ---------------------------------------------------------------
# Phase 4: w[i] = w[i] + alpha*A[i][j]*x[j]   (j sequential per i)
# ---------------------------------------------------------------
        xor     %eax, %eax              # i = 0
.L4_i:
        cmp     %r12, %rax
        jge     .L4_end
        vmovsd  (%r15,%rax,8), %xmm0    # acc = w[i]
        mov     %rax, %r10
        imul    %r12, %r10
        lea     (%r13,%r10,8), %rdi     # &A[i*n]
        xor     %r11d, %r11d            # j = 0
.L4_j:
        cmp     %r12, %r11
        jge     .L4_jend
        vmovsd  (%rdi,%r11,8), %xmm1    # A[i][j]
        vmulsd  %xmm14, %xmm1, %xmm1    # alpha*A[i][j]
        vmulsd  (%r14,%r11,8), %xmm1, %xmm1   # *x[j]
        vaddsd  %xmm1, %xmm0, %xmm0     # acc += term
        inc     %r11
        jmp     .L4_j
.L4_jend:
        vmovsd  %xmm0, (%r15,%rax,8)
        inc     %rax
        jmp     .L4_i
.L4_end:

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
.Lret:
        ret

        .size   gemver, .-gemver

        .section .note.GNU-stack,"",@progbits
