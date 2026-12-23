# syrk.S — x86-64 assembly implementation of syrk
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)

    .globl syrk
    .text

# Register usage:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#   r8  = i (outer loop)
#   r9  = j (inner loop)
#   r10 = k (inner-inner loop)
#   r11 = temporary
#   r12 = row start pointer in C for row i
#   r13 = row start pointer in A for row i
#   r14 = row start pointer in A for row j
#   r15 = m (preserved copy)

syrk:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rsi, %r15          # r15 = m

    xor    %r8, %r8            # i = 0
.Li_loop:
    cmp    %rdi, %r8
    jge    .Ldone

    # row pointer for C[i][*]
    mov    %r8, %r11
    imul   %rdi, %r11
    lea    (%rdx,%r11,8), %r12

    # row pointer for A[i][*]
    mov    %r8, %r11
    imul   %r15, %r11
    lea    (%rcx,%r11,8), %r13

    xor    %r9, %r9            # j = 0
.Lj_loop:
    cmp    %r8, %r9
    jg     .Lnext_i

    # row pointer for A[j][*]
    mov    %r9, %r11
    imul   %r15, %r11
    lea    (%rcx,%r11,8), %r14

    # compute dot product A[i][:] · A[j][:] over m elements
    vxorpd %ymm2, %ymm2, %ymm2   # accumulator
    xor    %r10, %r10            # k = 0

    # main vectorized loop, 4 at a time
    mov    %r15, %r11
    and    $-4, %r11             # r11 = m - (m % 4)
.Lk_vec:
    cmp    %r11, %r10
    jge    .Lk_tail

    vmovupd (%r13,%r10,8), %ymm3    # A[i][k:k+3]
    vmovupd (%r14,%r10,8), %ymm4    # A[j][k:k+3]
    vmulpd  %ymm4, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    add    $4, %r10
    jmp    .Lk_vec

.Lk_tail:
    cmp    %r15, %r10
    jge    .Ldot_done

    # scalar tail - use xmm3/xmm4/xmm5 but keep them separate from ymm2
.Lk_scalar:
    vmovsd  (%r13,%r10,8), %xmm3
    vmovsd  (%r14,%r10,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    inc    %r10
    cmp    %r15, %r10
    jl     .Lk_scalar

.Ldot_done:
    # horizontal reduce ymm2 -> xmm2 low double
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vmovddup %xmm2, %xmm2         # duplicate low to both — low is in xmm2[0]

    # now xmm2[0] = dot product
    # compute alpha * dot
    vmulsd  %xmm0, %xmm2, %xmm3   # alpha * dot

    # load C[i][j]
    movsd   (%r12,%r9,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4   # beta * C[i][j]

    vaddsd  %xmm4, %xmm3, %xmm3   # result
    movsd   %xmm3, (%r12,%r9,8)   # store back

    inc    %r9
    jmp    .Lj_loop

.Lnext_i:
    inc    %r8
    jmp    .Li_loop

.Ldone:
    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
