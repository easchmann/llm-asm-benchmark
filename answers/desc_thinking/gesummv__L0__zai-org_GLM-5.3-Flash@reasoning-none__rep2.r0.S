# ---------------------------------------------------------------------------
# gesummv.S -- void gesummv(long n, double alpha, double beta,
#                           const double *A, const double *B,
#                           double *tmp, const double *x, double *y);
#
#   for i:  tmp[i] = sum_j A[i][j]*x[j]
#           y[i]   = alpha*tmp[i] + beta*(sum_j B[i][j]*x[j])
#
# System V AMD64 (GNU assembler, AT&T syntax):
#   %rdi = n        %xmm0 = alpha
#   %rsi = A        %xmm1 = beta
#   %rdx = B
#   %rcx = tmp
#   %r8  = x
#   %r9  = y
#
# Uses only SSE2; performs no calls; %rbx is saved/restored.  The loops
# perform the floating point operations in exactly the same order as the
# reference C code (mul then add, sequential accumulation), so results are
# bit-for-bit identical.
# ---------------------------------------------------------------------------

        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        push    %rbx                    # save callee-saved register
        mov     %rdi, %rbx              # %rbx = n (row counter)
        shl     $3, %rdi                # %rdi = n*8 = bytes per row (inner bound)

.Louter:                                # ---- for i = n-1 down to 0 ----
        pxor    %xmm2, %xmm2            # tmpacc = 0.0
        pxor    %xmm3, %xmm3            # yacc   = 0.0
        xor     %eax, %eax              # %rax = 8*j (byte offset within row)

.Linner:                                # ---- for j = 0 .. n-1 ----
        movsd   (%r8,%rax), %xmm4       # %xmm4 = x[j]
        movsd   (%rsi,%rax), %xmm5      # %xmm5 = A[i][j]
        mulsd   %xmm4, %xmm5            # %xmm5 = A[i][j] * x[j]
        addsd   %xmm5, %xmm2            # tmpacc += A[i][j]*x[j]
        movsd   (%rdx,%rax), %xmm5      # %xmm5 = B[i][j]
        mulsd   %xmm4, %xmm5            # %xmm5 = B[i][j] * x[j]
        addsd   %xmm5, %xmm3            # yacc   += B[i][j]*x[j]
        add     $8, %rax                # ++j (byte offset)
        cmp     %rdi, %rax
        jb      .Linner                 # while (j < n)

        movsd   %xmm2, (%rcx)           # tmp[i] = tmpacc  (raw accumulation)
        mulsd   %xmm0, %xmm2            # %xmm2 = alpha * tmp[i]
        mulsd   %xmm1, %xmm3            # %xmm3 = beta  * yacc
        addsd   %xmm3, %xmm2            # %xmm2 = alpha*tmp[i] + beta*y_acc
        movsd   %xmm2, (%r9)            # y[i] = result

        add     %rdi, %rsi              # A row pointer -> start of next row
        add     %rdi, %rdx              # B row pointer -> start of next row
        add     $8, %rcx                # tmp++
        add     $8, %r9                 # y++
        dec     %rbx                    # next row
        jnz     .Louter

        pop     %rbx
        ret
        .size   gesummv, .-gesummv

        .section .note.GNU-stack,"",@progbits
