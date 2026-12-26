.globl gesummv
# void gesummv(long n, double alpha, double beta, const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64 calling convention:
#   n     -> rdi
#   alpha -> xmm0
#   beta  -> xmm1
#   A     -> rsi
#   B     -> rdx
#   tmp   -> rcx
#   x     -> r8
#   y     -> r9
#
# Uses AVX2 (vmovupd, vfmadd231pd). No external calls.
gesummv:
    push %rbx
    push %r12
    push %r13
    sub $16, %rsp                # room to save alpha, beta
    vmovsd %xmm0, (%rsp)         # save alpha
    vmovsd %xmm1, 8(%rsp)        # save beta

    mov %rdi, %rbx               # rbx = n
    xor %r10d, %r10d             # i = 0

.L_i_loop:
    cmp %rbx, %r10
    jge .L_done

    # ymm0 = sum of A[i][j]*x[j]
    # ymm1 = sum of B[i][j]*x[j]
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1

    xor %r11d, %r11d             # j = 0

    # If n >= 4, run the vector loop
    mov %rbx, %r12
    sub $4, %r12                 # r12 = n-4
    jl .L_reduce

.L_vec_loop:
    cmp %r12, %r11
    jg .L_reduce

    lea (,%r11,8), %r13          # offset = j*8

    vmovupd (%rsi,%r13), %ymm2   # A[i][j..j+3]
    vmovupd (%rdx,%r13), %ymm3   # B[i][j..j+3]
    vmovupd (%r8,%r13), %ymm4    # x[j..j+3]

    vfmadd231pd %ymm2, %ymm4, %ymm0   # ymm0 += A*x
    vfmadd231pd %ymm3, %ymm4, %ymm1   # ymm1 += B*x

    add $4, %r11
    jmp .L_vec_loop

.L_reduce:
    # horizontal reduce ymm0 and ymm1 to double in xmm0 and xmm1
    vextractf128 $1, %ymm0, %xmm5
    vaddpd %xmm0, %xmm5, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    vextractf128 $1, %ymm1, %xmm5
    vaddpd %xmm1, %xmm5, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

.L_scalar_loop:
    cmp %rbx, %r11
    jge .L_finish_inner

    lea (,%r11,8), %r13
    vmovsd (%rsi,%r13), %xmm2    # A[i][j]
    vmulsd (%r8,%r13), %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0

    vmovsd (%rdx,%r13), %xmm3    # B[i][j]
    vmulsd (%r8,%r13), %xmm3, %xmm3
    vaddsd %xmm3, %xmm1, %xmm1

    inc %r11
    jmp .L_scalar_loop

.L_finish_inner:
    # tmp[i] = xmm0  (sum over A*x)
    vmovsd %xmm0, (%rcx)

    # y[i] = alpha*tmp[i] + beta*sum_B
    vmovsd (%rsp), %xmm4         # alpha
    vmovsd 8(%rsp), %xmm5        # beta
    vmulsd %xmm4, %xmm0, %xmm4   # alpha * tmp[i]
    vmulsd %xmm5, %xmm1, %xmm5   # beta * y[i] partial
    vaddsd %xmm4, %xmm5, %xmm4   # final y[i]
    vmovsd %xmm4, (%r9)

    # move to next row of A and B
    mov %rbx, %r12
    shl $3, %r12                 # n*8
    add %r12, %rsi
    add %r12, %rdx
    add $8, %rcx                 # next tmp element
    add $8, %r9                  # next y element

    inc %r10                     # i++
    jmp .L_i_loop

.L_done:
    vzeroupper
    add $16, %rsp
    pop %r13
    pop %r12
    pop %rbx
    ret
