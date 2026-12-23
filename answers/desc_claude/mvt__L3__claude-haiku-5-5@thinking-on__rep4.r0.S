# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
#   x1[i] += sum_j A[i*n+j] * y_1[j]
#   x2[j] += sum_i A[i*n+j] * y_2[i]
#
# Arguments (System V AMD64):
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Uses SSE2 only (packed doubles, unaligned loads) with scalar tails.
# Callee-saved registers r12-r14 are preserved.

        .text
        .globl  mvt
        .type   mvt, @function

mvt:
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rdi, %r12
        andq    $-2, %r12               # r12 = n rounded down to even (vector limit)
        movq    %rdi, %r14
        shlq    $3, %r14                # r14 = row stride in bytes (n*8)

# ---------------------------------------------------------------
# Loop 1: x1[i] += dot(A row i, y_1)
# ---------------------------------------------------------------
        xorq    %r10, %r10              # i = 0
        movq    %r9, %r13               # r13 = current row pointer (starts at A)
.L1_outer:
        cmpq    %rdi, %r10
        jge     .L1_done

        xorpd   %xmm0, %xmm0            # packed accumulator
        xorq    %rax, %rax              # j = 0
.L1_vec:
        cmpq    %r12, %rax
        jge     .L1_vec_done
        movupd  (%r13,%rax,8), %xmm1    # A[i][j..j+1]
        movupd  (%rcx,%rax,8), %xmm2    # y_1[j..j+1]
        mulpd   %xmm2, %xmm1
        addpd   %xmm1, %xmm0
        addq    $2, %rax
        jmp     .L1_vec
.L1_vec_done:
        # horizontal add of the two lanes (SSE2 only)
        movapd  %xmm0, %xmm1
        unpckhpd %xmm1, %xmm1
        addsd   %xmm1, %xmm0

.L1_scalar:
        cmpq    %rdi, %rax
        jge     .L1_scalar_done
        movsd   (%r13,%rax,8), %xmm1
        mulsd   (%rcx,%rax,8), %xmm1
        addsd   %xmm1, %xmm0
        incq    %rax
        jmp     .L1_scalar
.L1_scalar_done:
        addsd   (%rsi,%r10,8), %xmm0    # x1[i] += acc
        movsd   %xmm0, (%rsi,%r10,8)

        addq    %r14, %r13              # next row
        incq    %r10
        jmp     .L1_outer
.L1_done:

# ---------------------------------------------------------------
# Loop 2: x2[j] += A[i][j] * y_2[i]   for each row i
# ---------------------------------------------------------------
        xorq    %r10, %r10              # i = 0
        movq    %r9, %r13               # r13 = current row pointer (starts at A)
.L2_outer:
        cmpq    %rdi, %r10
        jge     .L2_done

        movsd   (%r8,%r10,8), %xmm3     # t = y_2[i]
        unpcklpd %xmm3, %xmm3           # broadcast t to both lanes

        xorq    %rax, %rax              # j = 0
.L2_vec:
        cmpq    %r12, %rax
        jge     .L2_vec_done
        movupd  (%r13,%rax,8), %xmm1    # A[i][j..j+1]
        mulpd   %xmm3, %xmm1            # * t
        movupd  (%rdx,%rax,8), %xmm2    # x2[j..j+1]
        addpd   %xmm1, %xmm2
        movupd  %xmm2, (%rdx,%rax,8)
        addq    $2, %rax
        jmp     .L2_vec
.L2_vec_done:

.L2_scalar:
        cmpq    %rdi, %rax
        jge     .L2_scalar_done
        movsd   (%r13,%rax,8), %xmm1
        mulsd   %xmm3, %xmm1
        addsd   (%rdx,%rax,8), %xmm1
        movsd   %xmm1, (%rdx,%rax,8)
        incq    %rax
        jmp     .L2_scalar
.L2_scalar_done:

        addq    %r14, %r13              # next row
        incq    %r10
        jmp     .L2_outer
.L2_done:

        popq    %r14
        popq    %r13
        popq    %r12
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
