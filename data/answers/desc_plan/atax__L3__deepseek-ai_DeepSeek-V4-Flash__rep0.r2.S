.globl atax
.text

atax:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # %rdi = m, %rsi = n, %rdx = A, %rcx = x, %r8 = y, %r9 = tmp
    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # x
    movq %r8, %rbx           # y
    movq %r9, %rbp           # tmp

    # Compute n*8 in %r10
    movq %r13, %r10
    shlq $3, %r10            # r10 = n * 8

    # ------------------------------------------------------------------
    # First pass: tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    # ------------------------------------------------------------------
    xorq %r8, %r8            # i = 0
.L_outer1:
    cmpq %r12, %r8
    jge .L_end_outer1

    # row_start = A + i*n*8
    movq %r8, %rax
    imulq %r10, %rax
    addq %r14, %rax          # rax = row_start

    # j = 0
    xorq %rcx, %rcx

    # Initialize accumulator to zero (always)
    vxorpd %ymm0, %ymm0, %ymm0

    # Vector loop: process 4 doubles at a time (if n >= 4)
    movq %r13, %rdx
    andq $-4, %rdx           # n_aligned = n & ~3
    jz .L_tail1              # if n < 4, skip vector part

.L_vector1:
    # Load A[j..j+3] from (%rax) and x[j..j+3] from (%r15,%rcx,8)
    vmovupd (%rax), %ymm1
    vmovupd (%r15,%rcx,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    # Advance: 4 doubles
    addq $32, %rax
    addq $4, %rcx
    cmpq %rdx, %rcx
    jl .L_vector1

    # Horizontal sum of ymm0 -> scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0

.L_tail1:
    # Remaining elements (n % 4)
    cmpq %r13, %rcx
    jge .L_store_tmp

.L_tail_loop1:
    movsd (%r15,%rcx,8), %xmm1   # x[j]
    movsd (%rax), %xmm2           # A[i*n+j]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    addq $8, %rax
    incq %rcx
    cmpq %r13, %rcx
    jl .L_tail_loop1

.L_store_tmp:
    movsd %xmm0, (%rbp,%r8,8)    # tmp[i] = sum

    incq %r8
    jmp .L_outer1

.L_end_outer1:

    # ------------------------------------------------------------------
    # Second pass: y[j] = sum_{i=0}^{m-1} A[i*n+j] * tmp[i]
    # ------------------------------------------------------------------
    xorq %r8, %r8            # j = 0
.L_outer2:
    cmpq %r13, %r8
    jge .L_end_outer2

    vxorpd %xmm0, %xmm0, %xmm0   # y[j] = 0

    # Column pointer = A + j*8
    movq %r8, %rax
    shlq $3, %rax
    addq %r14, %rax

    xorq %r9, %r9            # i = 0
.L_inner2:
    cmpq %r12, %r9
    jge .L_store_y

    movsd (%rbp,%r9,8), %xmm1   # tmp[i]
    movsd (%rax), %xmm2         # A[i*n+j]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0

    addq %r10, %rax             # next row
    incq %r9
    jmp .L_inner2

.L_store_y:
    movsd %xmm0, (%rbx,%r8,8)   # y[j] = sum

    incq %r8
    jmp .L_outer2

.L_end_outer2:

    # Restore and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
