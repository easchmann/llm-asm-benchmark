.text
.globl gesummv
.type gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    movq %rdi, %rbx          # n -> rbx
    movq %rsi, %r12          # A -> r12
    movq %rdx, %r13          # B -> r13
    movq %rcx, %r14          # tmp -> r14
    movq %r8, %r15           # x -> r15
    movq %r9, %rbp           # y -> rbp

    xorl %edi, %edi          # i = 0
    testq %rbx, %rbx
    jz .Ldone                # n == 0 (not expected, but safe)

.Louter:
    # Compute row offset: i * n * 8
    movq %rdi, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    leaq (%r12,%rax), %rsi   # rsi = &A[i][0]
    leaq (%r13,%rax), %rdx   # rdx = &B[i][0]

    # Zero accumulators for sumA and sumB
    vxorpd %xmm2, %xmm2, %xmm2
    vxorpd %xmm3, %xmm3, %xmm3

    xorq %r8, %r8            # j = 0

    # Vectorized loop: process 4 doubles at a time
    movq %rbx, %rax
    shrq $2, %rax            # chunks = n / 4
    testq %rax, %rax
    jz .Lscalar_start

    movq %rax, %r10          # chunk counter

.Lvector:
    vmovupd (%r15,%r8,8), %ymm4     # x[j..j+3]
    vmovupd (%rsi,%r8,8), %ymm5     # A[i][j..j+3]
    vmulpd %ymm4, %ymm5, %ymm5      # A * x
    vaddpd %ymm5, %ymm2, %ymm2      # sumA += ...
    vmovupd (%rdx,%r8,8), %ymm6     # B[i][j..j+3]
    vmulpd %ymm4, %ymm6, %ymm6      # B * x
    vaddpd %ymm6, %ymm3, %ymm3      # sumB += ...

    addq $4, %r8
    decq %r10
    jnz .Lvector

    # Horizontal sum for sumA (ymm2) -> scalar in xmm2
    vextractf128 $1, %ymm2, %xmm5
    vaddpd %xmm2, %xmm5, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vmovapd %xmm4, %xmm2

    # Horizontal sum for sumB (ymm3) -> scalar in xmm3
    vextractf128 $1, %ymm3, %xmm5
    vaddpd %xmm3, %xmm5, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7
    vmovapd %xmm7, %xmm3

.Lscalar_start:
    # Scalar tail for remaining j
    cmpq %rbx, %r8
    jae .Linner_done

.Lscalar:
    movsd (%r15,%r8,8), %xmm4   # x[j]
    movsd (%rsi,%r8,8), %xmm5   # A[i][j]
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2          # sumA += A[i][j] * x[j]

    movsd (%rdx,%r8,8), %xmm6   # B[i][j]
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm3          # sumB += B[i][j] * x[j]

    incq %r8
    cmpq %rbx, %r8
    jb .Lscalar

.Linner_done:
    # tmp[i] = sumA
    movsd %xmm2, (%r14,%rdi,8)

    # y[i] = alpha * sumA + beta * sumB
    mulsd %xmm0, %xmm2          # alpha * sumA
    mulsd %xmm1, %xmm3          # beta * sumB
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rbp,%rdi,8)

    incq %rdi                   # i++
    cmpq %rbx, %rdi
    jb .Louter

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gesummv, .-gesummv
.section .note.GNU-stack,"",@progbits
