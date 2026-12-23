.globl mvt
mvt:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # Compute n*8 -> r15
    movq %rdi, %r15
    shlq $3, %r15              # r15 = n * 8

    # Initialize pointers
    movq %rsi, %r13            # r13 = x1 base
    movq %rdx, %r14            # r14 = x2 base (will reset per outer iter)
    movq %r9, %r12             # r12 = A row pointer for i=0

    xorl %r10d, %r10d          # i = 0

.Louter_loop:
    cmpq %rdi, %r10            # if i >= n, done
    jge .Ldone

    # Broadcast y_2[i] into ymm3
    vbroadcastsd (%r8, %r10, 8), %ymm3

    # Zero accumulator for x1[i]
    vxorpd %ymm0, %ymm0, %ymm0

    # Inner loop setup: j = 0
    xorl %r11d, %r11d

    # Reset x2 pointer for this row (r14 = base)
    movq %rdx, %r14

    # Vector main loop: while (j+4 <= n)
.Lvector_loop:
    leaq 4(%r11), %rax         # rax = j+4
    cmpq %rax, %rdi            # if n < j+4, break
    jl .Lscalar_loop

    # Load A[j..j+3]
    vmovupd (%r12), %ymm1
    # Load y_1[j..j+3]
    vmovupd (%rcx, %r11, 8), %ymm2

    # Accumulate for x1: ymm0 += A * y_1
    vfmadd231pd %ymm2, %ymm1, %ymm0

    # Load x2[j..j+3]
    vmovupd (%r14), %ymm4
    # x2 += A * y2_broadcast
    vfmadd231pd %ymm3, %ymm1, %ymm4
    vmovupd %ymm4, (%r14)

    # Advance pointers/counters
    addq $32, %r12             # A += 4 doubles
    addq $32, %r14             # x2 += 4 doubles
    addq $4, %r11              # j += 4
    jmp .Lvector_loop

.Lscalar_loop:
    cmpq %rdi, %r11            # if j >= n, done inner
    jge .Lfinish_inner

    # Scalar: a = A[j]
    movsd (%r12), %xmm5        # xmm5 = a

    # x1_accum += a * y_1[j]
    movsd (%rcx, %r11, 8), %xmm6
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm0         # accumulate in low double of ymm0

    # x2[j] += a * y_2[i]
    movsd (%r14), %xmm6        # load current x2[j]
    vfmadd231sd %xmm5, %xmm3, %xmm6   # xmm6 += a * y2_broadcast
    movsd %xmm6, (%r14)

    # Advance
    addq $8, %r12
    addq $8, %r14
    incq %r11
    jmp .Lscalar_loop

.Lfinish_inner:
    # Horizontal add ymm0 to get sum for x1[i]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd %xmm0, %xmm1, %xmm0

    # Add to x1[i]
    addsd (%r13), %xmm0
    movsd %xmm0, (%r13)

    # Advance outer loop
    incq %r10                  # i++
    addq $8, %r13              # x1 pointer++
    addq %r15, %r12            # A row pointer += n*8
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
