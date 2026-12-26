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
#   r12 = row offset in C
#   r13 = row offset in A
#   r14 = column offset in A (used for transpose access)

syrk:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # We'll use r15 = m (to be safe)
    mov    %rsi, %r15

    # Loop over i from 0 to n-1
    xor    %r8, %r8               # i = 0
.Li_loop:
    cmp    %rdi, %r8
    jge    .Ldone

    # row offset for C: i * n
    mov    %r8, %r11
    imul   %rdi, %r11             # r11 = i * n
    lea    (%rdx,%r11,8), %r12    # r12 = C + i*n*8  (pointer to row i of C)

    # Loop over j from 0 to i (lower triangle)
    xor    %r9, %r9               # j = 0
.Lj_loop:
    cmp    %r8, %r9
    jg     .Lnext_i

    # Compute dot product A[i][:] · A[j][:] over m elements
    # We'll accumulate in ymm2
    vxorpd %ymm2, %ymm2, %ymm2   # acc = 0
    xor    %r10, %r10             # k = 0

    # Compute row offsets
    mov    %r8, %r13
    imul   %r15, %r13             # r13 = i * m
    lea    (%rcx,%r13,8), %r13    # r13 = A + i*m*8

    mov    %r9, %r14
    imul   %r15, %r14             # r14 = j * m
    lea    (%rcx,%r14,8), %r14    # r14 = A + j*m*8

    # m >= 1, so we can handle remainder
    mov    %r15, %rax
    and    $3, %rax               # m % 4

    # Main vectorized loop: k = 0; k < m - (m%4); k += 4
    mov    %r15, %r11
    sub    %rax, %r11             # r11 = m - (m%4)
    xor    %r10, %r10
.Lk_vec:
    cmp    %r11, %r10
    jge    .Lk_tail

    vmovupd (%r13,%r10,8), %ymm3   # load A[i][k:k+3]
    vmovupd (%r14,%r10,8), %ymm4   # load A[j][k:k+3]
    vmulpd  %ymm4, %ymm3, %ymm5    # element-wise multiply
    vaddpd  %ymm5, %ymm2, %ymm2    # accumulate

    add    $4, %r10
    jmp    .Lk_vec

.Lk_tail:
    # Scalar tail for remaining elements
    cmp    %r15, %r10
    jge    .Lfinish_dot

.Lk_scalar:
    vmovsd  (%r13,%r10,8), %xmm3   # load A[i][k]
    vmovsd  (%r14,%r10,8), %xmm4   # load A[j][k]
    vmulsd  %xmm4, %xmm3, %xmm5    # multiply
    vaddsd  %xmm5, %xmm2, %xmm2    # add to low part of ymm2 (we‘ll handle later)

    inc    %r10
    cmp    %r15, %r10
    jl     .Lk_scalar

.Lfinish_dot:
    # Reduce ymm2 horizontal sum
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2    # add high and low parts
    vhaddpd %xmm2, %xmm2, %xmm2    # horizontal add (low two doubles)
    vmovddup %xmm2, %xmm2          # duplicate low to both lanes — but we need low only
    # Actually easier: use vzeroupper and then scalar add
    vzeroupper
    vmovsd  %xmm2, %xmm3           # low double from dot product
    # Now we have dot product in xmm3

    # Compute C[i][j] = alpha * dot + beta * C[i][j]
    # Load current C[i][j]
    mov    (%r12,%r9,8), %xmm4     # C[i][j]
    vmulsd  %xmm1, %xmm4, %xmm4    # beta * C[i][j]
    vmulsd  %xmm0, %xmm3, %xmm3    # alpha * dot
    vaddsd  %xmm4, %xmm3, %xmm3    # result

    # Store back
    movsd   %xmm3, (%r12,%r9,8)

    inc    %r9
    jmp    .Lj_loop

.Lnext_i:
    inc    %r8
    jmp    .Li_loop

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
