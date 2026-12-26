.section .text
.globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# System V: rdi=n, rsi=m, rdx=C, rcx=A, xmm0=alpha, xmm1=beta

syrk:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save m (used to advance pointers)
    movq %rsi, %r12          # r12 = m
    # rbx = m & -4  (largest multiple of 4 <= m)
    movq %rsi, %rbx
    andq $-4, %rbx

    # r9 = C row pointer (current row i)
    movq %rdx, %r9           # r9 = C
    # r8 = A row pointer for row i
    movq %rcx, %r8           # r8 = A

    xorq %r13, %r13          # r13 = i   (outer loop counter)

.Louter_i:
    cmpq %rdi, %r13          # if i >= n done
    jge .Ldone

    # r10 = A row pointer for row j, starts at A each i
    movq %rcx, %r10          # r10 = A

    xorq %r14, %r14          # r14 = j

.Linner_j:
    cmpq %r13, %r14          # if j > i done
    jg .Lnext_i

    # ---- compute dot product d = sum_k A[i][k] * A[j][k] ----
    # r8 = row i, r10 = row j
    movq %r8, %rax           # rax = row i
    movq %r10, %r15          # r15 = row j

    vxorpd %ymm2, %ymm2, %ymm2   # accumulator = 0
    xorq %r11, %r11              # k = 0

    # vector part: while k < rbx
    cmpq %rbx, %r11
    jge .Lscalar_tail

.Lvector_loop:
    vmovupd (%rax,%r11,8), %ymm3     # load A[i][k..k+3]
    vmovupd (%r15,%r11,8), %ymm4     # load A[j][k..k+3]
    vmulpd %ymm4, %ymm3, %ymm3       # multiply
    vaddpd %ymm3, %ymm2, %ymm2       # accumulate
    addq $4, %r11
    cmpq %rbx, %r11
    jl .Lvector_loop

.Lscalar_tail:
    # reduce ymm2 to scalar sum
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2   # xmm2[0] = sum

    # scalar tail: while k < m
.Lscalar_loop:
    cmpq %r12, %r11
    jge .Lscalar_done
    movsd (%rax,%r11,8), %xmm3
    movsd (%r15,%r11,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    incq %r11
    jmp .Lscalar_loop

.Lscalar_done:
    # d is now in xmm2[0]

    # ---- update C[i][j] ----
    # C_ij = beta * C_ij + alpha * d
    # load C_ij
    movq %r9, %rax           # rax = row i of C
    movq (%rax,%r14,8), %xmm3 # C[i][j]
    mulsd %xmm1, %xmm3       # beta * C
    mulsd %xmm0, %xmm2       # alpha * d
    addsd %xmm2, %xmm3       # sum
    movsd %xmm3, (%rax,%r14,8) # store back

    # advance r10 to next row j
    addq %r12, %r10
    addq %r12, %r10
    addq %r12, %r10
    addq %r12, %r10
    # Actually we need to advance by 8*m, but note r10 is a pointer
    # We can use imul or lea; simpler: multiply
    # r12 holds m, so do leaq (%r10,%r12,8), %r10
    # But we already used r10; do it properly:
    leaq (%r10,%r12,8), %r10

    incq %r14
    jmp .Linner_j

.Lnext_i:
    # advance C row pointer by n (8*n)
    leaq (%r9,%rdi,8), %r9
    # advance A row i pointer by m (8*m)
    leaq (%r8,%r12,8), %r8
    incq %r13
    jmp .Louter_i

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
