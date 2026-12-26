# void gesummv(long n, double alpha, double beta, const double *A,
#               const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64:
#   n    -> rdi        alpha -> xmm0
#   A    -> rsi        beta  -> xmm1
#   B    -> rdx
#   tmp  -> rcx
#   x    -> r8
#   y    -> r9
#
# Computes, for each row i:
#   tmp[i] = sum_j A[i][j]*x[j]
#   y[i]   = alpha*tmp[i] + beta*(sum_j B[i][j]*x[j])
#
# The inner sums are computed with 4-wide AVX accumulation plus a
# scalar tail for the last (n mod 4) columns.

    .text
    .globl  gesummv
    .type   gesummv, @function
gesummv:
    push    %rbx
    push    %r12

    # r11 = 8*n  (bytes per row / total bytes of the vectors)
    mov     %rdi, %r11
    shl     $3, %r11

    # rbx = x base pointer
    mov     %r8, %rbx

    # rax = 8 * (n & ~3) : bytes handled by the vector loop
    mov     %rdi, %rax
    and     $-4, %rax
    shl     $3, %rax

    # r10 = row index i
    xor     %r10d, %r10d

.row_loop:
    vxorpd  %ymm2, %ymm2, %ymm2        # accA = 0
    vxorpd  %ymm3, %ymm3, %ymm3        # accB = 0

    # ----- vector part: j = 0 .. rax step 4 doubles (32 bytes) -----
    xor     %r8d, %r8d                 # byte offset into row / x
    jmp     .vec_check
.vec_loop:
    vmovupd (%rbx,%r8), %ymm4          # x[j..j+3]
    vmulpd  (%rsi,%r8), %ymm4, %ymm5   # A[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%r8), %ymm4, %ymm5   # B[i][j..j+3] * x[j..j+3]
    vaddpd  %ymm5, %ymm3, %ymm3
    add     $32, %r8
.vec_check:
    cmp     %rax, %r8
    jb      .vec_loop

    # ----- reduce accA (ymm2) to a scalar in xmm2 -----
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2        # {a0+a2, a1+a3}
    vunpckhpd %xmm2, %xmm2, %xmm4      # {a1+a3, -}
    vaddsd  %xmm4, %xmm2, %xmm2        # sumA

    # ----- reduce accB (ymm3) to a scalar in xmm3 -----
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3        # sumB

    # ----- scalar tail: j = rax .. 8*n step 8 -----
    jmp     .tail_check
.tail_loop:
    vmovsd  (%rsi,%rax), %xmm4
    vmulsd  (%rbx,%rax), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2        # sumA += A[i][j]*x[j]
    vmovsd  (%rdx,%rax), %xmm5
    vmulsd  (%rbx,%rax), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3        # sumB += B[i][j]*x[j]
    add     $8, %rax
    # rax is scratch beyond this point; restore it for the next row below
.tail_check:
    cmp     %r11, %rax
    jb      .tail_loop

    # rax was consumed by the tail loop; recompute the vector limit
    mov     %rdi, %rax
    and     $-4, %rax
    shl     $3, %rax

    # ----- store tmp[i] and y[i] -----
    vmovsd  %xmm2, (%rcx)              # tmp[i] = sumA
    vmulsd  %xmm0, %xmm2, %xmm4        # alpha * sumA
    vmulsd  %xmm1, %xmm3, %xmm5        # beta  * sumB
    vaddsd  %xmm5, %xmm4, %xmm4        # y[i]
    vmovsd  %xmm4, (%r9)

    # ----- advance row pointers and loop over rows -----
    add     $8, %rcx                   # next tmp element
    add     $8, %r9                    # next y element
    add     %r11, %rsi                 # next A row
    add     %r11, %rdx                 # next B row
    inc     %r10
    cmp     %rdi, %r10
    jb      .row_loop

    vzeroupper
    pop     %r12
    pop     %rbx
    ret
    .size   gesummv, .-gesummv
