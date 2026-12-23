# void mvt(long n, double *x1, double *x2, const double *y_1,
#           const double *y_2, const double *A)
#
# x1 += A * y_1   and   x2 += A^T * y_2
#
# GNU assembler, AT&T syntax, x86-64 System V, SSE2/AVX/AVX2 only.

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        # Arguments:
        #   rdi = n
        #   rsi = x1
        #   rdx = x2
        #   rcx = y_1
        #   r8  = y_2
        #   r9  = A
        push    %rbx
        push    %r12
        push    %r13
        push    %r14

        mov     %rdi, %rbx              # rbx = n
        mov     %r9,  %r12              # r12 = A (persists)
        mov     %rsi, %r13              # r13 = x1
        mov     %rdx, %r14              # r14 = x2

        mov     %rbx, %r11              # r11 = n & ~3  (whole 4-element groups)
        and     $-4,  %r11

# ------------------------------------------------------------------
# Loop 1:  x1[i] += sum_j A[i][j] * y_1[j]
# ------------------------------------------------------------------
        xor     %esi, %esi              # rsi = i
.L1_outer:
        cmp     %rbx, %rsi
        jae     .L1_done
        imul    %rbx, %rsi, %rax        # rax = i*n  (three-operand: rax = rsi*rbx)
        lea     (%r12,%rax,8), %r10     # r10 = A + i*n  (row base, element units)

        vxorpd  %ymm0, %ymm0, %ymm0     # vector row accumulator
        vxorpd  %xmm5, %xmm5, %xmm5     # scalar tail partial
        xor     %eax, %eax              # rax = j

.L1_vec:
        cmp     %r11, %rax
        jae     .L1_tail
        vmovupd (%r10,%rax,8), %ymm1    # A[i][j..j+3]
        vmovupd (%rcx,%rax,8), %ymm2    # y_1[j..j+3]
        vmulpd  %ymm1, %ymm2, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        add     $4,   %rax
        jmp     .L1_vec

.L1_tail:
        cmp     %rbx, %rax
        jae     .L1_hsum
        movsd   (%r10,%rax,8), %xmm1    # A[i][j]
        mulsd   (%rcx,%rax,8), %xmm1    # * y_1[j]
        addsd   %xmm1, %xmm5
        inc     %rax
        jmp     .L1_tail

.L1_hsum:
        # horizontal sum of ymm0 (safe even when r11 == 0: ymm0 is zero)
        vextractf128 $1, %ymm0, %xmm1   # xmm1 = s2, s3
        vaddpd  %xmm0, %xmm1, %xmm1     # lanes = s2+s0, s3+s1
        vhaddpd %xmm1, %xmm1, %xmm2     # both lanes = grand total

        vaddsd  %xmm5, %xmm2, %xmm2     # add scalar tail partial
        addsd   (%r13,%rsi,8), %xmm2    # add existing x1[i]
        movsd   %xmm2, (%r13,%rsi,8)    # store back
        inc     %rsi
        jmp     .L1_outer

.L1_done:

# ------------------------------------------------------------------
# Loop 2:  x2[j] += A[i][j] * y_2[i]  for all i, j
#          (A traversed row-major; rank-1 update on x2)
# ------------------------------------------------------------------
        xor     %esi, %esi              # rsi = i
.L2_outer:
        cmp     %rbx, %rsi
        jae     .L2_done
        imul    %rbx, %rsi, %rax        # rax = i*n
        lea     (%r12,%rax,8), %r10     # r10 = A + i*n (row base)

        vbroadcastsd (%r8), %ymm0       # ymm0 = y_2[i] in all lanes
        add     $8,   %r8

        xor     %eax, %eax              # rax = j

.L2_vec:
        cmp     %r11, %rax
        jae     .L2_tail
        vmovupd (%r10,%rax,8), %ymm1    # A[i][j..j+3]
        vmovupd (%r14,%rax,8), %ymm2    # x2[j..j+3]
        vmulpd  %ymm1, %ymm0, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%r14,%rax,8)
        add     $4,   %rax
        jmp     .L2_vec

.L2_tail:
        cmp     %rbx, %rax
        jae     .L2_next
        movsd   (%r10,%rax,8), %xmm1    # A[i][j]
        mulsd   %xmm0, %xmm1            # * y_2[i]   (low lane of ymm0)
        movsd   (%r14,%rax,8), %xmm2    # x2[j]
        addsd   %xmm1, %xmm2
        movsd   %xmm2, (%r14,%rax,8)
        inc     %rax
        jmp     .L2_tail

.L2_next:
        inc     %rsi
        jmp     .L2_outer

.L2_done:
        vzeroupper
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   mvt, .-mvt
