# ---------------------------------------------------------------------------
# gesummv:  y[i] = alpha * sum_j A[i][j] * x[j]  +  beta * sum_j B[i][j] * x[j]
#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64 argument registers:
#   n     -> %rdi      alpha -> %xmm0     beta  -> %xmm1
#   A     -> %rsi      B     -> %rdx      tmp   -> %rcx (unused scratch)
#   x     -> %r8       y     -> %r9
#
# A and B are n x n, row-major: element (i,j) lives at index i*n + j.
# tmp is not needed to compute the result, so %rcx (the tmp pointer) is
# freely reused as the per-row element offset counter.
# ---------------------------------------------------------------------------
        .text
        .globl  gesummv
        .type   gesummv, @function
        .p2align 4
gesummv:
        movq    %rdi, %rax                  # rax = n
        shlq    $3, %rax                    # rax = n*8 = row stride in bytes
        testq   %rdi, %rdi
        jle     .Ldone                      # robustness for n <= 0

.Lrow_loop:                                 # ============ row i ================
        vxorpd  %xmm4, %xmm4, %xmm4         # sumA = 0  (dot of A[i,:] with x)
        vxorpd  %xmm5, %xmm5, %xmm5         # sumB = 0  (dot of B[i,:] with x)
        xorl    %ecx, %ecx                  # rcx  = byte offset of column j

                                            # ---- sweep all n columns ----------
.Lelem_loop:
        cmpq    %rax, %rcx                  # done with row?
        jae     .Lrow_end

        vmovsd  (%r8,%rcx), %xmm6           # xmm6 = x[j]
        vmovsd  (%rsi,%rcx), %xmm2          # xmm2 = A[i][j]
        vmulsd  %xmm6, %xmm2, %xmm2         # xmm2 = A[i][j] * x[j]
        vaddsd  %xmm2, %xmm4, %xmm4         # sumA += product

        vmovsd  (%rdx,%rcx), %xmm3          # xmm3 = B[i][j]
        vmulsd  %xmm6, %xmm3, %xmm3         # xmm3 = B[i][j] * x[j]
        vaddsd  %xmm3, %xmm5, %xmm5         # sumB += product

        addq    $8, %rcx                    # next column (8 bytes)
        jmp     .Lelem_loop

.Lrow_end:                                  # ---- finish row i ------------------
        vmulsd  %xmm0, %xmm4, %xmm4         # xmm4 = alpha * sumA
        vmulsd  %xmm1, %xmm5, %xmm5         # xmm5 = beta  * sumB
        vaddsd  %xmm5, %xmm4, %xmm4         # xmm4 = alpha*sumA + beta*sumB
        vmovsd  %xmm4, (%r9)                # y[i] = result

        addq    $8, %r9                     # advance y
        addq    %rax, %rsi                  # A row i -> row i+1
        addq    %rax, %rdx                  # B row i -> row i+1
        decq    %rdi
        jnz     .Lrow_loop

.Ldone:
        ret

        .size   gesummv, . - gesummv

        .section .note.GNU-stack, "", @progbits
