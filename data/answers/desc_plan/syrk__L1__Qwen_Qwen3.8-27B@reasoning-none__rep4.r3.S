# x86-64 assembly implementation of syrk
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V calling convention:
#   %rdi = n
#   %rsi = m
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rdx = C
#   %rcx = A
#
# C is n x n, A is n x m, both row-major.
# Updates lower triangle of C: C[i][j] = beta*C[i][j] + alpha * dot(A[i], A[j]) for j <= i.

.text
.globl syrk
.type syrk, @function

syrk:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Move alpha and beta to safe registers
    movapd %xmm0, %xmm4    # %xmm4 = alpha
    movapd %xmm1, %xmm5    # %xmm5 = beta

    # Set up variables
    movq %rdi, %r12        # r12 = n
    movq %rsi, %r13        # r13 = m
    movq %rdx, %r14        # r14 = C base
    movq %rcx, %r15        # r15 = A base

    # Precompute strides in bytes
    movq %r12, %rax
    salq $3, %rax          # rax = n * 8 (stride for C)
    movq %r13, %rcx
    salq $3, %rcx          # rcx = m * 8 (stride for A)

    # Outer loop: i from 0 to n-1
    xorq %rax, %rax        # i = 0
.Louter:
    cmpq %r12, %rax
    jge .Ldone

    # Row i base pointers
    # C_row_i = C + i * (n*8)
    # A_row_i = A + i * (m*8)
    movq %r12, %rdx
    salq $3, %rdx          # rdx = n*8
    imulq %rax, %rdx       # rdx = i * n * 8
    leaq (%r14, %rdx), %rbx   # rbx = &C[i][0]

    movq %r13, %r8
    salq $3, %r8           # r8 = m*8
    imulq %rax, %r8        # r8 = i * m * 8
    leaq (%r15, %r8), %r9  # r9 = &A[i][0]

    # Inner loop: j from 0 to i
    xorq %r10, %r10        # j = 0
.Linner:
    cmpq %rax, %r10
    jg .Lnext_i            # if j > i, next i

    # Compute A_row_j = A + j * (m*8)
    movq %r13, %rdx
    salq $3, %rdx          # rdx = m*8
    imulq %r10, %rdx       # rdx = j * m * 8
    leaq (%r15, %rdx), %r11  # r11 = &A[j][0]

    # Compute dot product of A[i] (r9) and A[j] (r11) over m elements
    # Using SSE2: process 2 doubles at a time
    xorpd %xmm0, %xmm0     # accumulator = 0

    # Vector iterations: m / 2
    movq %r13, %rdx
    shrq $1, %rdx          # rdx = m / 2

    # Pointers for k-loop
    movq %r9, %r8          # r8 = current ptr into A[i]
    movq %r11, %r9         # r9 = current ptr into A[j]

.Lk_loop:
    testq %rdx, %rdx
    jz .Lk_tail

    movupd (%r8), %xmm1    # load A[i][k], A[i][k+1]
    movupd (%r9), %xmm2    # load A[j][k], A[j][k+1]
    mulpd %xmm2, %xmm1
    addpd %xmm1, %xmm0
    addq $16, %r8
    addq $16, %r9
    decq %rdx
    jmp .Lk_loop

.Lk_tail:
    # If m is odd, process one more element
    movq %r13, %rdx
    andq $1, %rdx
    testq %rdx, %rdx
    jz .Lk_done

    movsd (%r8), %xmm1
    movsd (%r9), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

.Lk_done:
    # Combine the two lanes of xmm0
    movapd %xmm0, %xmm1
    shufpd $0x1, %xmm1, %xmm1   # swap lanes
    addsd %xmm1, %xmm0           # xmm0[0] = total sum

    # Compute C[i][j] = beta * C[i][j] + alpha * sum
    # C[i][j] = C + i*n*8 + j*8
    # rbx = &C[i][0], so C[i][j] = rbx + j*8
    leaq (%rbx, %r10, 8), %rdx   # rdx = &C[i][j]

    movsd (%rdx), %xmm1           # load C[i][j]
    mulsd %xmm5, %xmm1            # beta * C[i][j]

    movapd %xmm0, %xmm2           # xmm2 = sum
    mulsd %xmm4, %xmm2            # alpha * sum

    addsd %xmm2, %xmm1            # result

    movsd %xmm1, (%rdx)           # store back

    # Next j
    incq %r10
    jmp .Linner

.Lnext_i:
    incq %rax
    jmp .Louter

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size syrk, .-syrk
