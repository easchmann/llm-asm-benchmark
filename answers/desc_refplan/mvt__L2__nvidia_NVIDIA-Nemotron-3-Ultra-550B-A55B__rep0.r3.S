.code64
.section .text
.global mvt
.type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# Computes:
#   x1 = x1 + A * y_1
#   x2 = x2 + A^T * y_2
# A is n x n row-major. x1, x2, y_1, y_2 have n elements. x1 and x2 are updated in place.
# No aliasing between arrays. n >= 1.

mvt:
    # System V AMD64 calling convention:
    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # r10 = row index i, r11 = column index j, rax = vector limit (n & -4)
    # ymm2 = dot-product accumulator for x1[i] (4 lanes)
    # ymm3 = broadcast of y_2[i]
    # ymm0, ymm1, ymm4, ymm5 = temporaries

    xor     %r10, %r10            # i = 0

.outer_loop:
    cmp     %rdi, %r10
    jge     .done                 # if i >= n, exit

    # Clear accumulator for x1[i]
    vxorpd  %ymm2, %ymm2, %ymm2

    # Broadcast y_2[i] into ymm3 (keep a copy in xmm3 for scalar tail)
    vmovsd  (%r8, %r10, 8), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # Vector limit = n rounded down to multiple of 4
    mov     %rdi, %rax
    and     $-4, %rax
    xor     %r11, %r11            # j = 0

.vector_loop:
    cmp     %rax, %r11
    jge     .reduce_vector        # if j >= vector_limit, go to reduction

    # Load 4 elements of A row (r9 points to current row)
    vmovupd (%r9, %r11, 8), %ymm4
    # Load 4 elements of y_1
    vmovupd (%rcx, %r11, 8), %ymm5

    # ymm2 += ymm4 * ymm5  (accumulate dot product for x1[i])
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # x2[j:j+3] += A[i][j:j+3] * y_2[i]
    vmulpd  %ymm4, %ymm3, %ymm0
    vmovupd (%rdx, %r11, 8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx, %r11, 8)

    add     $4, %r11
    jmp     .vector_loop

.reduce_vector:
    # Reduce ymm2 (4 lanes) to a scalar in xmm2[0]
    vextractf128 $1, %ymm2, %xmm0   # high 128 bits (lanes 2,3) -> xmm0
    vaddpd %xmm0, %xmm2, %xmm2      # xmm2 = low128 + high128 -> [sum0+sum2, sum1+sum3]
    vhaddpd %xmm2, %xmm2, %xmm2     # horizontal add -> xmm2[0] = total sum

    # Scalar tail: j from vector_limit to n-1
    mov     %rax, %r11
.scalar_loop_body:
    cmp     %rdi, %r11
    jge     .update_x1              # if j >= n, done with row

    vmovsd  (%r9, %r11, 8), %xmm4      # A[i][j]
    vmovsd  (%rcx, %r11, 8), %xmm5     # y_1[j]

    # Accumulate dot product for x1[i]
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    # x2[j] += A[i][j] * y_2[i]  (xmm3 still holds y_2[i])
    vmovsd  (%rdx, %r11, 8), %xmm0     # x2[j]
    vmulsd  %xmm4, %xmm3, %xmm1        # A[i][j] * y_2[i]
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx, %r11, 8)

    inc     %r11
    jmp     .scalar_loop_body

.update_x1:
    # x1[i] += accumulated dot product
    vmovsd  (%rsi, %r10, 8), %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi, %r10, 8)

    # Advance to next row
    inc     %r10
    # Row stride = n * 8 bytes
    mov     %rdi, %rax
    shl     $3, %rax
    add     %rax, %r9                 # r9 += row stride
    jmp     .outer_loop

.done:
    vzeroupper
    ret
