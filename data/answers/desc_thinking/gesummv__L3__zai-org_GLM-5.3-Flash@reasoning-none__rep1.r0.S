# ---------------------------------------------------------------------------
# gesummv — polybench-style kernel:
#
#     y[i] = alpha * sum_j A[i][j]*x[j]  +  beta * sum_j B[i][j]*x[j]
#
# A and B are n x n matrices, row-major: element (i,j) at index i*n + j.
# x, tmp, y have n elements each.  tmp is not needed here: both dot products
# and the final scale/add are kept in registers while walking each row once.
#
# GNU as, AT&T syntax, System V AMD64.  Only SSE2-class scalar math done in
# VEX (AVX) form plus 256-bit AVX vector math; no AVX-512, no function calls.
# ---------------------------------------------------------------------------

    .text
    .p2align 4
    .globl  gesummv
    .type   gesummv, @function

# System V AMD64 incoming arguments:
#   rdi = n (long)      xmm0 = alpha
#   rsi = A             xmm1 = beta
#   rdx = B             rcx  = tmp (scratch, unused)
#   r8  = x             r9   = y
#
# Internal registers (all caller-saved; no calls are made):
#   rdi = n               r10 = row count-down
#   rsi = A row pointer   r11 = n & ~3 (width of vectorized part)
#   rdx = B row pointer
#   r9  = y cursor        r8  = x base
#   rcx = j index
#   xmm2 = accA           xmm3 = accB         xmm4/5/6 = temps

gesummv:
    movq    %rdi, %r10                     # process n rows
    movq    %rdi, %r11
    andq    $-4, %r11                      # r11 = n - (n % 4)

.Lrow:                                         # ---- one output row ----
    vxorpd  %xmm2, %xmm2, %xmm2            # accA = 0 (VEX.128 zeroes ymm2)
    vxorpd  %xmm3, %xmm3, %xmm3            # accB = 0
    xorl    %ecx, %ecx                     # j = 0

.Lvec:                                         # 4 doubles per iteration
    vmovupd (%r8,%rcx,8), %ymm4            # x[j..j+3]
    vmovupd (%rsi,%rcx,8), %ymm5           # A[i][j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5            # A .* x
    vaddpd  %ymm5, %ymm2, %ymm2            # accA += A .* x
    vmovupd (%rdx,%rcx,8), %ymm6           # B[i][j..j+3]
    vmulpd  %ymm4, %ymm6, %ymm6            # B .* x
    vaddpd  %ymm6, %ymm3, %ymm3            # accB += B .* x
    addq    $4, %rcx
    cmpq    %r11, %rcx
    jb      .Lvec

    vextractf128 $1, %ymm2, %xmm4          # reduce accA -> scalar (low lane)
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4          # reduce accB -> scalar (low lane)
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

    movq    %r11, %rcx                     # tail: the (n % 4) leftovers
.Ltail:
    vmovsd  (%r8,%rcx,8), %xmm4            # x[j]
    vmovsd  (%rsi,%rcx,8), %xmm5           # A[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5            # A[i][j] * x[j]
    vaddsd  %xmm5, %xmm2, %xmm2            # accA += ...
    vmovsd  (%rdx,%rcx,8), %xmm5           # B[i][j]
    vmulsd  %xmm4, %xmm5, %xmm5            # B[i][j] * x[j]
    vaddsd  %xmm5, %xmm3, %xmm3            # accB += ...
    incq    %rcx
    cmpq    %rdi, %rcx                     # while (j < n)
    jb      .Ltail

    vmulsd  %xmm0, %xmm2, %xmm2            # alpha * dot(row of A, x)
    vmulsd  %xmm1, %xmm3, %xmm3            # beta  * dot(row of B, x)
    vaddsd  %xmm3, %xmm2, %xmm2            # y_i = alpha*... + beta*...
    vmovsd  %xmm2, (%r9)                   # y[i]

    addq    $8, %r9                        # advance y cursor
    leaq    (%rsi,%rdi,8), %rsi            # A row pointer += n doubles
    leaq    (%rdx,%rdi,8), %rdx            # B row pointer += n doubles
    decq    %r10
    jnz     .Lrow

    vzeroupper
    ret

.Lend:
    .size gesummv, .Lend-gesummv

    .section .note.GNU-stack, "", @progbits
