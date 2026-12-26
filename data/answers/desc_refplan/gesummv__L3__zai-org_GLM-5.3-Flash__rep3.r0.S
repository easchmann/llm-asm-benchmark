# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]
# tmp[i] receives alpha-unbiased A-row sum (A-sum times 1).
#
# GNU assembler, AT&T syntax, System V AMD64 ABI, Linux.

    .text
    .globl  gesummv
    .type   gesummv, @function

# Register assignment on entry:
#   rdi = n        xmm0 = alpha
#   rsi = A        xmm1 = beta
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y
#
# Internal registers:
#   rbx = n (constant)
#   rbp = row stride in bytes (8*n)
#   rax = n rounded down to a multiple of 4 (vector loop bound)
#   rdi = row counter i (counts down)
#   r10 = vector loop column index j
#   r11 = scalar loop column index j
#   rsi = pointer to current row of A (advances by 8*n per row)
#   rdx = pointer to current row of B (advances by 8*n per row)
#   rcx = pointer to current tmp element (advances by 8 per row)
#   r9  = pointer to current y element (advances by 8 per row)
#   ymm2/ymm3 = A/B accumulators; ymm4/ymm5/ymm6, xmm4/xmm5/xmm6 = temporaries
#   xmm0/xmm1 (alpha/beta) are preserved throughout.

gesummv:
    push    rbx
    push    rbp

    mov     rbx, rdi                 # save n
    lea     rbp, [rdi*8]             # row stride in bytes = 8*n
    mov     rax, rbx
    and     rax, -4                  # vector loop bound: n & ~3

row_loop:                            # process row i
    vxorpd  ymm2, ymm2, ymm2         # A accumulator
    vxorpd  ymm3, ymm3, ymm3         # B accumulator

    xor     r10d, r10d               # j = 0
vec_loop:
    cmp     r10, rax                 # while j < (n & ~3)
    jae     vec_done

    vmovupd ymm4, [r8 + r10*8]       # x[j..j+3]
    vmulpd  ymm5, ymm4, [rsi + r10*8]        # A[i][j..j+3] * x
    vaddpd  ymm2, ymm2, ymm5
    vmulpd  ymm5, ymm4, [rdx + r10*8]        # B[i][j..j+3] * x
    vaddpd  ymm3, ymm3, ymm5

    add     r10, 4
    jmp     vec_loop
vec_done:

    # horizontal reduction of the A accumulator
    vextractf128 xmm4, ymm2, 1
    vaddpd  xmm2, xmm2, xmm4
    vunpckhpd xmm5, xmm2, xmm2
    vaddsd  xmm2, xmm2, xmm5         # xmm2 = A-sum

    # horizontal reduction of the B accumulator
    vextractf128 xmm4, ymm3, 1
    vaddpd  xmm3, xmm3, xmm4
    vunpckhpd xmm5, xmm3, xmm3
    vaddsd  xmm3, xmm3, xmm5         # xmm3 = B-sum

    mov     r11, rax                 # j = n & ~3
scalar_loop:
    cmp     r11, rbx                 # while j < n
    jae     scalar_done

    vmovsd  xmm4, [r8 + r11*8]       # x[j]
    vmulsd  xmm5, xmm4, [rsi + r11*8]        # A[i][j] * x[j]
    vaddsd  xmm2, xmm2, xmm5
    vmulsd  xmm5, xmm4, [rdx + r11*8]        # B[i][j] * x[j]
    vaddsd  xmm3, xmm3, xmm5

    inc     r11
    jmp     scalar_loop
scalar_done:

    vmovsd  [rcx], xmm2              # tmp[i] = A-sum
    vmulsd  xmm4, xmm0, xmm2         # alpha * A-sum
    vmulsd  xmm5, xmm1, xmm3         # beta  * B-sum
    vaddsd  xmm6, xmm4, xmm5
    vmovsd  [r9], xmm6               # y[i] = alpha*A-sum + beta*B-sum

    add     rcx, 8                   # advance tmp pointer
    add     r9, 8                    # advance y pointer
    add     rsi, rbp                 # advance A row pointer
    add     rdx, rbp                 # advance B row pointer

    dec     rdi                      # next row
    jnz     row_loop

    vzeroupper
    pop     rbp
    pop     rbx
    ret

    .size   gesummv, .-gesummv

# Notes on correctness:
#  - For n < 4 the vector loop body never executes (rax == 0) and the scalar
#    loop handles all columns.
#  - For n not a multiple of 4 the scalar loop covers the trailing columns,
#    so no element beyond column n-1 is ever read.
#  - y is unconditionally written for every i, so its initial contents
#    never matter; tmp is used only as the intermediate A-row sum.
#  - The four-lane vector accumulation sums each row in a different
#    association than a purely scalar loop; results agree up to rounding.
#  - All vector loads/stores are unaligned-safe (AVX permits unaligned
#    memory operands).
