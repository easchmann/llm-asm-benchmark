.text
.globl trmv
trmv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments
    movq %rdi, %rbx      # rbx = n
    movq %rsi, %r12      # r12 = L
    movq %rdx, %r13      # r13 = x
    movq %rcx, %r14      # r14 = y

    xorl %r15d, %r15d    # i = 0

.Louter_loop:
    cmpq %rbx, %r15
    jge .Ldone

    # Compute row_ptr = L + i * n * 8
    movq %r15, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    leaq (%r12,%rax), %r8   # r8 = row_ptr

    # Initialize accumulators
    vxorpd %xmm3, %xmm3, %xmm3   # scalar sum = 0.0
    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator = 0.0
    xorl %r9d, %r9d              # j = 0

    # Check if i >= 3 (so vector loop can process at least one 4‑element chunk)
    movq %r15, %rcx
    subq $3, %rcx                # rcx = i - 3
    jl .Lscalar_start

.Lvector_loop:
    cmpq %rcx, %r9
    jg .Lvector_done
    vmovupd (%r13,%r9,8), %ymm1  # load x[j..j+3]
    vmovupd (%r8,%r9,8), %ymm2   # load L[i][j..j+3]
    vmulpd %ymm2, %ymm1, %ymm1   # elementwise multiply
    vaddpd %ymm1, %ymm0, %ymm0   # accumulate
    addq $4, %r9
    jmp .Lvector_loop

.Lvector_done:
    # Reduce the 4‑lane vector accumulator to a scalar in xmm0 and add to xmm3
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0   # xmm0 = low half + high half
    vhaddpd %xmm0, %xmm0, %xmm0  # xmm0 = (a0+a1) + (a2+a3) in both lanes
    vaddsd %xmm0, %xmm3, %xmm3   # scalar_sum += vector_sum

.Lscalar_start:
    # Scalar remainder: j from current r9 to i
    movq %r15, %rcx              # rcx = i
    cmpq %rcx, %r9
    jg .Lstore_sum

.Lscalar_loop:
    movsd (%r8,%r9,8), %xmm0
    mulsd (%r13,%r9,8), %xmm0
    addsd %xmm0, %xmm3
    incq %r9
    cmpq %rcx, %r9
    jle .Lscalar_loop

.Lstore_sum:
    # y[i] = scalar_sum
    movsd %xmm3, (%r14,%r15,8)
    incq %r15
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
