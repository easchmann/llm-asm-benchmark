.globl mvt
.text

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
# System V: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A

mvt:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx          # n
    movq %rsi, %r12          # x1
    movq %rdx, %r13          # x2
    movq %rcx, %r14          # y_1
    movq %r8, %r15           # y_2
    movq %r9, %rbp           # A

    # -------------------------------------------------
    # Part 1: x1 += A * y_1
    # -------------------------------------------------
    xorq %rdi, %rdi          # i = 0
.L1_outer:
    cmpq %rbx, %rdi
    jge .L1_done

    movq %rdi, %rax
    imulq %rbx, %rax
    leaq (%rbp,%rax,8), %r10   # &A[i*n]

    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator
    xorq %rsi, %rsi              # j = 0

    movq %rbx, %rcx
    andq $-4, %rcx             # n4 = n & ~3

.L1_vector:
    cmpq %rcx, %rsi
    jge .L1_scalar_start

    vmovupd (%r10,%rsi,8), %ymm1
    vmovupd (%r14,%rsi,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    addq $4, %rsi
    jmp .L1_vector

.L1_scalar_start:
    vxorpd %xmm4, %xmm4, %xmm4   # scalar accumulator
    cmpq %rbx, %rsi
    jge .L1_tail_done

.L1_scalar:
    movsd (%r10,%rsi,8), %xmm1
    movsd (%r14,%rsi,8), %xmm2
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm4, %xmm4
    incq %rsi
    cmpq %rbx, %rsi
    jl .L1_scalar

.L1_tail_done:
    # Add scalar tail to vector accumulator: broadcast scalar and add
    vbroadcastsd %xmm4, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    # Horizontal reduction of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    movsd (%r12,%rdi,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    movsd %xmm0, (%r12,%rdi,8)

    incq %rdi
    jmp .L1_outer

.L1_done:
    # -------------------------------------------------
    # Part 2: x2 += A^T * y_2
    # -------------------------------------------------
    xorq %rdi, %rdi          # j (column of A)
.L2_outer:
    cmpq %rbx, %rdi
    jge .L2_done

    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator for columns
    xorq %rsi, %rsi              # i (row of A)

    movq %rbx, %rcx
    andq $-4, %rcx             # n4 = n & ~3

.L2_vector:
    cmpq %rcx, %rsi
    jge .L2_scalar_start

    # Load 4 elements from column j: A[i*n+j], A[(i+1)*n+j], A[(i+2)*n+j], A[(i+3)*n+j]
    movq %rsi, %rax
    imulq %rbx, %rax
    addq %rdi, %rax
    leaq (%rbp,%rax,8), %r10

    # Load four scalars and pack into a ymm register
    movsd (%r10), %xmm1
    movsd (%r10,%rbx,8), %xmm2
    movsd (%r10,%rbx,16), %xmm3
    movsd (%r10,%rbx,24), %xmm4

    vpinsrq $0, %xmm1, %xmm0, %xmm0  # dummy, will be overwritten
    # Better: use vpunpcklqdq etc., but easier: use scalar loads and insert with vpinsrq on GP regs?
    # Actually, use vinsertf128 after building two xmm registers via vpunpcklqdq.
    # We'll do: load four into xmm1 (low), xmm2 (high), then insertf128.
    vinsertf128 $1, %xmm3, %ymm1, %ymm1
    vinsertf128 $0, %xmm1, %ymm1, %ymm1
    # But we need order: [A(i), A(i+1), A(i+2), A(i+3)]
    # Let's do it differently:
    vmovsd (%r10), %xmm1
    vmovsd (%r10,%rbx,8), %xmm2
    vpunpcklqdq %xmm2, %xmm1, %xmm1  # xmm1 = [A(i), A(i+1)]
    vmovsd (%r10,%rbx,16), %xmm3
    vmovsd (%r10,%rbx,24), %xmm4
    vpunpcklqdq %xmm4, %xmm3, %xmm3  # xmm3 = [A(i+2), A(i+3)]
    vinsertf128 $1, %xmm3, %ymm1, %ymm1

    # Load 4 elements from y_2
    vmovupd (%r15,%rsi,8), %ymm2

    vmulpd %ymm2, %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    addq $4, %rsi
    jmp .L2_vector

.L2_scalar_start:
    vxorpd %xmm4, %xmm4, %xmm4   # scalar accumulator
    cmpq %rbx, %rsi
    jge .L2_tail_done

.L2_scalar:
    movq %rsi, %rax
    imulq %rbx, %rax
    addq %rdi, %rax
    leaq (%rbp,%rax,8), %r10

    movsd (%r10), %xmm1
    movsd (%r15,%rsi,8), %xmm2
    mulsd %xmm2, %xmm1
    vaddsd %xmm1, %xmm4, %xmm4
    incq %rsi
    cmpq %rbx, %rsi
    jl .L2_scalar

.L2_tail_done:
    # Add scalar tail to vector accumulator
    vbroadcastsd %xmm4, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    # Horizontal reduction
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    movsd (%r13,%rdi,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    movsd %xmm0, (%r13,%rdi,8)

    incq %rdi
    jmp .L2_outer

.L2_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
