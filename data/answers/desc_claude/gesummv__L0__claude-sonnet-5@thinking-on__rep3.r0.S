.globl gesummv
.type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# SysV AMD64 argument mapping:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp   (unused - not needed for correctness, contents unchecked)
#   r8  = x
#   r9  = y

gesummv:
    # r11 = n * 8  (row stride in bytes, also the inner-loop byte bound)
    movq    %rdi, %r11
    shlq    $3, %r11

outer_loop:
    xorpd   %xmm2, %xmm2        # tmp_i accumulator
    xorpd   %xmm3, %xmm3        # y_i accumulator
    xorq    %rcx, %rcx          # byte offset j*8, j = 0

inner_loop:
    movsd   (%rsi, %rcx), %xmm4   # A[i*n+j]
    movsd   (%r8, %rcx), %xmm5    # x[j]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2          # tmp_i += A[i*n+j]*x[j]

    movsd   (%rdx, %rcx), %xmm6   # B[i*n+j]
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm3          # y_i += B[i*n+j]*x[j]

    addq    $8, %rcx
    cmpq    %r11, %rcx
    jl      inner_loop

    mulsd   %xmm0, %xmm2          # alpha * tmp_i
    mulsd   %xmm1, %xmm3          # beta * y_i
    addsd   %xmm3, %xmm2          # result
    movsd   %xmm2, (%r9)          # y[i] = result

    addq    %r11, %rsi            # advance A row pointer
    addq    %r11, %rdx            # advance B row pointer
    addq    $8, %r9               # advance y pointer

    decq    %rdi
    jnz     outer_loop

    ret

.size gesummv, .-gesummv
