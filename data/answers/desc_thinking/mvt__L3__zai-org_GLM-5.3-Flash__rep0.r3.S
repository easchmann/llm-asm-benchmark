# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# Computes:
#   x1[i] += sum_j A[i*n + j] * y_1[j]        (A      * y_1 added to x1)
#   x2[i] += sum_j A[j*n + i] * y_2[j]        (A transposed * y_2 added to x2)
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX/AVX2 only (no AVX-512), makes no calls.
#
# Arguments: rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Callee-saved registers used (all saved/restored):
#   rbx = A base pointer
#   r12 = outer loop counter (rows, constant n restored in it)
#   r13 = inner loop counter
#   r14 = n, kept CONSTANT through the whole function
#   r15 = moving pointer (y_1 in part 1, x2 in part 2)
# Scratch: r10 (moving A pointer), r11 (moving x1 pointer)

    .text
    .globl mvt

mvt:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r14          # r14 = n (never modified afterwards)
    mov  %r9,  %rbx          # rbx = A base pointer
    mov  %r9,  %r10          # r10 = moving A pointer (walks rows/elements)
    mov  %rsi, %r11          # r11 = moving x1 pointer
    mov  %r14, %r12          # r12 = outer row counter = n

# ------------------------------------------------------------------
# Part 1: x1[i] += dot(row i of A, y_1)
# ------------------------------------------------------------------
.Lp1_row:
    vxorpd %ymm0, %ymm0, %ymm0      # vector accumulator: lanes hold the
                                    # per-lane sums of 4 consecutive columns
    vxorpd %xmm2, %xmm2, %xmm2      # scalar accumulator for the tail
    mov  %r14, %r13                 # inner counter = n (reset for every row)
    mov  %rcx, %r15                 # r15 = moving y_1 pointer (reset every row)

.Lp1_vec:                            # process 4 columns per iteration
    cmp  $4, %r13
    jl   .Lp1_tail
    vmovupd (%r10), %ymm4            # A[i][j .. j+3]
    vmovupd (%r15), %ymm5            # y_1[j .. j+3]
    vmulpd  %ymm5, %ymm4, %ymm4      # element-wise products
    vaddpd  %ymm4, %ymm0, %ymm0      # accumulate
    add  $32, %r10
    add  $32, %r15
    sub  $4, %r13
    jmp  .Lp1_vec

.Lp1_tail:                           # scalar remainder: 0..3 columns
    test %r13, %r13
    jz   .Lp1_done
.Lp1_sc:
    vmovsd (%r10), %xmm4             # A[i][m]
    vmulsd (%r15), %xmm4, %xmm4      # * y_1[m]
    vaddsd %xmm4, %xmm2, %xmm2       # accumulate into scalar accumulator
    add  $8, %r10
    add  $8, %r15
    dec  %r13
    jnz  .Lp1_sc

.Lp1_done:                           # horizontal reduce of the 4 lanes
    vextractf128 $1, %ymm0, %xmm1    # xmm1 = (s2, s3)
    vaddpd  %xmm1, %xmm0, %xmm0      # xmm0 = (s0+s2, s1+s3)
    vpermilpd $1, %xmm0, %xmm1       # xmm1 = (s1+s3, s0+s2)
    vaddsd  %xmm1, %xmm0, %xmm0      # xmm0[0] = total dot product
    vaddsd  %xmm2, %xmm0, %xmm0      # add the scalar tail products
    vaddsd  (%r11), %xmm0, %xmm0     # add the original x1[i]
    vmovsd  %xmm0, (%r11)            # store result
    add  $8, %r11                    # advance x1

    dec  %r12
    jnz  .Lp1_row                    # r10 now points at the next row of A

# ------------------------------------------------------------------
# Part 2: x2[i] += y_2[j] * A[j*n + i]   (transposed multiply)
#
# For each j: broadcast y_2[j], multiply row j of A element-wise and add
# it to x2[0..n-1].  r10 walks A, r8 walks y_2, r15 (x2) is reset to the
# base rdx on every outer iteration.
# ------------------------------------------------------------------
    mov  %r14, %r12                  # outer counter = n
    mov  %rbx, %r10                  # r10 = moving A pointer (restart at base)
                                     # r8 = moving y_2 pointer (still = y_2 base)

.Lp2_row:
    vbroadcastsd (%r8), %ymm6        # all lanes = y_2[j]
    mov  %rdx, %r15                  # r15 = moving x2 pointer (reset every j)
    mov  %r14, %r13                  # inner counter = n (reset every j)

.Lp2_vec:                            # process 4 indices per iteration
    cmp  $4, %r13
    jl   .Lp2_tail
    vmovupd (%r15), %ymm0            # x2[m .. m+3]
    vmovupd (%r10), %ymm1            # A[j][m .. m+3]
    vmulpd  %ymm6, %ymm1, %ymm1      # * y_2[j]
    vaddpd  %ymm1, %ymm0, %ymm0      # accumulate into x2
    vmovupd %ymm0, (%r15)            # store back
    add  $32, %r10
    add  $32, %r15
    sub  $4, %r13
    jmp  .Lp2_vec

.Lp2_tail:                           # scalar remainder: 0..3 indices
    test %r13, %r13
    jz   .Lp2_next
.Lp2_sc:
    vmovsd (%r15), %xmm0             # x2[m]
    vmovsd (%r10), %xmm1             # A[j][m]
    vmulsd %xmm6, %xmm1, %xmm1       # * y_2[j]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r15)             # store back
    add  $8, %r10
    add  $8, %r15
    dec  %r13
    jnz  .Lp2_sc

.Lp2_next:
    add  $8, %r8                     # advance y_2 to element j+1
    dec  %r12
    jnz  .Lp2_row                    # r10 already points at the next row of A

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret

    .size mvt, .-mvt
