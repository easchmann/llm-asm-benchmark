# mvt: y-vector matrix-vector update (x1 += A*y_1, x2 += A^T*y_2)
#
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# Argument registers (System V):
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Each x1[i] and x2[i] accumulates its products in the same order as the
# reference C loops (j ascending), so the rounding is identical. The second
# loop is interchanged to j-outer / i-inner, which keeps the per-element order
# and lets it use contiguous SSE2 packed operations on rows of A.
# Only caller-saved registers are used, so nothing needs to be preserved.

        .text
        .globl  mvt
        .type   mvt, @function

mvt:
        # ---- Loop 1: x1[i] += sum_j A[i*n+j] * y_1[j] ----
        xor     %r10, %r10              # i = 0
.Li:
        cmp     %rdi, %r10
        jge     .Li_done
        movsd   (%rsi,%r10,8), %xmm0    # acc = x1[i]
        mov     %r10, %rax
        imul    %rdi, %rax              # rax = i*n
        lea     (%r9,%rax,8), %r11      # r11 = &A[i*n]
        xor     %rax, %rax              # j = 0
.Lj1:
        cmp     %rdi, %rax
        jge     .Lj1_done
        movsd   (%r11,%rax,8), %xmm1    # A[i*n+j]
        mulsd   (%rcx,%rax,8), %xmm1    # * y_1[j]
        addsd   %xmm1, %xmm0            # acc += product
        inc     %rax
        jmp     .Lj1
.Lj1_done:
        movsd   %xmm0, (%rsi,%r10,8)    # x1[i] = acc
        inc     %r10
        jmp     .Li
.Li_done:

        # ---- Loop 2: x2[i] += sum_j A[j*n+i] * y_2[j] ----
        # Interchanged to j-outer, i-inner (same per-element summation order).
        xor     %r10, %r10              # j = 0
.Lj2:
        cmp     %rdi, %r10
        jge     .Lj2_done
        movsd   (%r8,%r10,8), %xmm0     # y_2[j]
        unpcklpd %xmm0, %xmm0           # broadcast y_2[j] to both lanes
        mov     %r10, %rax
        imul    %rdi, %rax              # rax = j*n
        lea     (%r9,%rax,8), %r11      # r11 = &A[j*n]
        mov     %rdi, %rcx
        and     $-2, %rcx               # rcx = n rounded down to even
        xor     %rax, %rax              # i = 0
.Lp2:
        cmp     %rcx, %rax
        jge     .Lp2_done
        movupd  (%r11,%rax,8), %xmm1    # A[j*n+i], A[j*n+i+1]
        mulpd   %xmm0, %xmm1            # * y_2[j]
        movupd  (%rdx,%rax,8), %xmm2    # x2[i], x2[i+1]
        addpd   %xmm1, %xmm2
        movupd  %xmm2, (%rdx,%rax,8)
        add     $2, %rax
        jmp     .Lp2
.Lp2_done:
        cmp     %rdi, %rax              # odd n: one scalar element left
        jge     .Lj2_next
        movsd   (%r11,%rax,8), %xmm1
        mulsd   %xmm0, %xmm1
        addsd   (%rdx,%rax,8), %xmm1    # prod + x2[i]
        movsd   %xmm1, (%rdx,%rax,8)
.Lj2_next:
        inc     %r10
        jmp     .Lj2
.Lj2_done:
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
