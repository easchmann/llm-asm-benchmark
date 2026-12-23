# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]
# tmp[i] receives the unweighted A-row sum.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI, Linux.

    .text
    .globl  gesummv
    .type   gesummv, @function

# Entry state (System V):
#   %rdi = n        %xmm0 = alpha
#   %rsi = A        %xmm1 = beta
#   %rdx = B
#   %rcx = tmp
#   %r8  = x
#   %r9  = y
#
# Internal registers:
#   %rbx = n (constant)
#   %rbp = row stride in bytes (8*n)
#   %rax = n rounded down to a multiple of 4 (vector loop bound)
#   %rdi = row counter i
#   %r10 = vector loop column index j
#   %r11 = scalar loop column index j
#   %rsi / %rdx = pointer to current row of A / B (advance 8*n per row)
#   %rcx / %r9  = pointer to current tmp / y element (advance 8 per row)
#   %ymm2/%ymm3 = A/B accumulators; %ymm4/%ymm5, %xmm4..%xmm6 = temporaries
#   %xmm0/%xmm1 (alpha/beta) are preserved throughout.

gesummv:
    push    %rbx
    push    %rbp

    mov     %rdi, %rax
    and     $-4, %rax                # vector loop bound: n & ~3
    lea     (,%rdi,8), %rbp          # row stride in bytes = 8*n
    mov     %rdi, %rbx               # save n

row_loop:                            # process row i
    vxorpd  %ymm2, %ymm2, %ymm2      # A accumulator
    vxorpd  %ymm3, %ymm3, %ymm3      # B accumulator

    xor     %r10d, %r10d             # j = 0
vec_loop:
    cmp     %rax, %r10               # while j < (n & ~3)
    jae     vec_done

    vmovupd (%r8,%r10,8), %ymm4      # x[j..j+3]
    vmulpd  (%rsi,%r10,8), %ymm4, %ymm5   # A[i][j..j+3] * x
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%r10,8), %ymm4, %ymm5   # B[i][j..j+3] * x
    vaddpd  %ymm5, %ymm3, %ymm3

    add     $4, %r10
    jmp     vec_loop
vec_done:

    # horizontal reduction of the A accumulator
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2      # %xmm2 = A-sum

    # horizontal reduction of the B accumulator
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3      # %xmm3 = B-sum

    mov     %rax, %r11               # j = n & ~3
scalar_loop:
    cmp     %rbx, %r11               # while j < n
    jae     scalar_done

    vmovsd  (%r8,%r11,8), %xmm4      # x[j]
    vmulsd  (%rsi,%r11,8), %xmm4, %xmm5   # A[i][j] * x[j]
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%r11,8), %xmm4, %xmm5   # B[i][j] * x[j]
    vaddsd  %xmm5, %xmm3, %xmm3

    inc     %r11
    jmp     scalar_loop
scalar_done:

    vmovsd  %xmm2, (%rcx)            # tmp[i] = A-sum
    vmulsd  %xmm2, %xmm0, %xmm4      # alpha * A-sum
    vmulsd  %xmm3, %xmm1, %xmm5      # beta  * B-sum
    vaddsd  %xmm5, %xmm4, %xmm6
    vmovsd  %xmm6, (%r9)             # y[i] = alpha*A-sum + beta*B-sum

    add     $8, %rcx                 # advance tmp pointer
    add     $8, %r9                  # advance y pointer
    add     %rbp, %rsi               # advance A row pointer
    add     %rbp, %rdx               # advance B row pointer

    dec     %rdi                     # next row
    jnz     row_loop

    vzeroupper
    pop     %rbp
    pop     %rbx
    ret

    .size   gesummv, .-gesummv

# Notes on correctness:
#  - For n < 4 the vector loop body never executes (%rax == 0) and the
#    scalar loop handles all columns.
#  - For n not a multiple of 4 the scalar loop covers the trailing columns,
#    so no element beyond column n-1 is ever read.
#  - y is unconditionally written for every i, so its initial contents
#    never matter; tmp is used only as the intermediate A-row sum.
#  - The four-lane vector accumulation sums each row in a different
#    association than a purely scalar loop; results agree up to rounding.
#  - All vector loads/stores are unaligned-safe (AVX permits unaligned
#    memory operands).
