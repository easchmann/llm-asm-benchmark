# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# Computes, for each row i:
#   tmp[i] = sum_j A[i*n+j]*x[j]
#   y[i]   = sum_j B[i*n+j]*x[j]
#   y[i]   = alpha*tmp[i] + beta*y[i]
#
# System V AMD64 argument mapping:
#   rdi = n, xmm0 = alpha, xmm1 = beta,
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# Bug fixed from previous version: the row stride was computed with
#   lea (%rdi,%rdi,8), %r13   ->  9*n, not 8*n!
# which advanced A/B by the wrong amount each row (reading garbage -> huge
# errors) and, because the outer-loop bound compares against that stride,
# the row loop ran more than n iterations -> writes outside tmp[]/y[].
# The stride is now computed correctly with shl $3.

        .text
        .globl  gesummv
        .type   gesummv, @function
gesummv:
        push    %rbx
        push    %r12
        push    %r13
        push    %r15

        mov     %rdi, %r13              # r13 = n
        shl     $3, %r13                # r13 = n * 8 (row stride in bytes)
        xor     %r10d, %r10d            # r10 = i * 8 (byte offset of current row)

.Lrow_loop:
        # Set up per-row pointers
        mov     %rsi, %rbx              # rbx = &A[i*n]
        mov     %rdx, %r11              # r11 = &B[i*n]
        mov     %r8,  %r15              # r15 = &x[0]
        mov     %rdi, %r12              # r12 = n (element counter)

        # Zero the two accumulators
        xorps   %xmm2, %xmm2            # xmm2 = sum of A row * x
        xorps   %xmm3, %xmm3            # xmm3 = sum of B row * x

.Linner_loop:
        movsd   (%r15), %xmm4           # xmm4 = x[j]
        movsd   (%rbx), %xmm5           # xmm5 = A[i*n+j]
        mulsd   %xmm4, %xmm5            # xmm5 = A[i*n+j] * x[j]
        addsd   %xmm5, %xmm2            # xmm2 += product

        movsd   (%r11), %xmm6           # xmm6 = B[i*n+j]
        mulsd   %xmm4, %xmm6            # xmm6 = B[i*n+j] * x[j]
        addsd   %xmm6, %xmm3            # xmm3 += product

        add     $8, %rbx                # advance A row pointer
        add     $8, %r11                # advance B row pointer
        add     $8, %r15                # advance x pointer
        dec     %r12
        jnz     .Linner_loop

        # tmp[i] = sumA
        movsd   %xmm2, (%rcx,%r10)

        # y[i] = alpha * tmp[i] + beta * sumB
        movapd  %xmm0, %xmm4
        mulsd   %xmm2, %xmm4            # alpha * tmp[i]
        movapd  %xmm1, %xmm5
        mulsd   %xmm3, %xmm5            # beta * sumB
        addsd   %xmm5, %xmm4
        movsd   %xmm4, (%r9,%r10)

        # Advance A and B to the next row
        add     %r13, %rsi
        add     %r13, %rdx
        add     $8, %r10                # next row byte offset
        cmp     %r13, %r10
        jb      .Lrow_loop

        pop     %r15
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   gesummv, .-gesummv
        .section .note.GNU-stack,"",@progbits
