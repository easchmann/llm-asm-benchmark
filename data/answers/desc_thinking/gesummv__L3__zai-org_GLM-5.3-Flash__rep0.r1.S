# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]
# A, B row-major: element (i, j) at index i*n + j.
# tmp is optional scratch and is not needed.
#
# System V register assignment (each named arg gets its own slot):
#   n  -> rdi    alpha -> xmm0   beta -> xmm1
#   A  -> rsi    B  -> rdx       tmp  -> rcx
#   x  -> r8     y  -> r9
#
# Internal usage:
#   r12 = n, r13 = A, r14 = B, r15 = x, rbx = y
#   r10 = i (row index), r11 = j (column index)
#   rax = row pointer of A, rcx = row pointer of B (tmp not needed)
#   ymm2 = accA, ymm3 = accB, ymm4/ymm5 = temporaries
#   rdi, xmm4 reused as scratch

        .text
        .globl gesummv
        .align 16
gesummv:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r12              # r12 = n
        mov     %rsi, %r13              # r13 = A
        mov     %rdx, %r14              # r14 = B
        mov     %r8,  %r15              # r15 = x
        mov     %r9,  %rbx              # rbx = y

        xor     %r10, %r10              # i = 0

.Louter:
        # row pointers: base + (i * n) * 8 bytes
        mov     %r10, %rdi
        imul    %r12, %rdi              # rdi = i * n
        lea     (%r13,%rdi,8), %rax     # rax = A row i
        lea     (%r14,%rdi,8), %rcx     # rcx = B row i

        vpxor   %ymm2, %ymm2, %ymm2     # accA = 0
        vpxor   %ymm3, %ymm3, %ymm3     # accB = 0

        xor     %r11, %r11              # j = 0

        # ---- vectorized inner loop: blocks of 4 columns ----
.Lvinner:
        mov     %r11, %rdi
        add     $4, %rdi
        cmp     %r12, %rdi
        ja      .Lrem                   # need j+4 <= n to process 4

        vmovupd (%rax,%r11,8), %ymm4    # A[i][j..j+3]
        vmulpd  (%r15,%r11,8), %ymm4, %ymm4   # * x[j..j+3]
        vaddpd  %ymm4, %ymm2, %ymm2     # accA += products

        vmovupd (%rcx,%r11,8), %ymm5    # B[i][j..j+3]
        vmulpd  (%r15,%r11,8), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm3, %ymm3     # accB += products

        add     $4, %r11
        jmp     .Lvinner

        # ---- scalar remainder (0..3 elements) ----
.Lrem:
        cmp     %r12, %r11
        jae     .Lrowdone

        movsd   (%rax,%r11,8), %xmm4    # A[i][j]
        mulsd   (%r15,%r11,8), %xmm4    #   * x[j]
        addsd   %xmm4, %xmm2            # accA += product

        movsd   (%rcx,%r11,8), %xmm5    # B[i][j]
        mulsd   (%r15,%r11,8), %xmm5
        addsd   %xmm5, %xmm3            # accB += product

        inc     %r11
        jmp     .Lrem

.Lrowdone:
        # ---- horizontal reduction of ymm2 (accA) and ymm3 (accB) ----
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm2     # (accA0+accA2, accA1+accA3)
        vhaddpd %xmm2, %xmm2, %xmm2     # full sum in both lanes

        vextractf128 $1, %ymm3, %xmm4
        vaddpd  %xmm4, %xmm3, %xmm3
        vhaddpd %xmm3, %xmm3, %xmm3

        # ---- y[i] = alpha * accA + beta * accB ----
        vmulsd  %xmm0, %xmm2, %xmm2     # * alpha
        vmulsd  %xmm1, %xmm3, %xmm3     # * beta
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rbx,%r10,8)    # y[i] = result

        inc     %r10
        cmp     %r12, %r10
        jb      .Louter

        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
