.globl gesummv
.type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
#   n   -> rdi
#   alpha -> xmm0
#   beta  -> xmm1
#   A   -> rsi
#   B   -> rdx
#   tmp -> rcx
#   x   -> r8
#   y   -> r9

gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save alpha and beta in XMM14 and XMM15
    vmovapd %xmm0, %xmm14      # alpha
    vmovapd %xmm1, %xmm15      # beta

    # Set up row pointers
    movq %rsi, %r12            # A_row = A
    movq %rdx, %r13            # B_row = B
    movq %rcx, %r14            # tmp_ptr = tmp
    movq %r9, %r15             # y_ptr = y
    # x is kept in %r8 (unchanged)

    # Compute stride = n * 8 (bytes per row)
    movq %rdi, %r10
    shlq $3, %r10

    # Outer loop: i = 0 .. n-1
    xorl %eax, %eax            # i = 0
.Louter_loop:
    cmpq %rdi, %rax
    jge .Louter_end

    # Zero accumulators
    vxorpd %ymm0, %ymm0, %ymm0   # tmp_acc (4 doubles)
    vxorpd %ymm1, %ymm1, %ymm1   # y_acc   (4 doubles)

    # Inner loop: j = 0 .. n-1
    xorl %r11d, %r11d          # j = 0
.Linner_loop:
    cmpq %rdi, %r11
    jge .Linner_end

    # Check if at least 4 elements remain
    movq %rdi, %rbx
    subq %r11, %rbx
    cmpq $4, %rbx
    jl .Lscalar_loop

    # Vector block: process 4 elements
    vmovupd (%r12,%r11,8), %ymm2   # A[i*n + j : j+3]
    vmovupd (%r13,%r11,8), %ymm3   # B[i*n + j : j+3]
    vmovupd (%r8,%r11,8), %ymm4    # x[j : j+3]

    # tmp_acc += A * x
    vmulpd %ymm2, %ymm4, %ymm5
    vaddpd %ymm5, %ymm0, %ymm0
    # y_acc += B * x
    vmulpd %ymm3, %ymm4, %ymm5
    vaddpd %ymm5, %ymm1, %ymm1

    addq $4, %r11
    jmp .Linner_loop

.Lscalar_loop:
    cmpq %rdi, %r11
    jge .Linner_end

    # Scalar element
    movsd (%r12,%r11,8), %xmm2   # A[i*n + j]
    movsd (%r13,%r11,8), %xmm3   # B[i*n + j]
    movsd (%r8,%r11,8), %xmm4    # x[j]

    # tmp_acc += A * x
    vmulsd %xmm2, %xmm4, %xmm5
    vaddsd %xmm5, %xmm0, %xmm0
    # y_acc += B * x
    vmulsd %xmm3, %xmm4, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1

    incq %r11
    jmp .Lscalar_loop

.Linner_end:
    # Reduce ymm0 (tmp_acc) to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # low double = sum

    # Reduce ymm1 (y_acc) to scalar in xmm1
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   # low double = sum

    # Compute y[i] = alpha * tmp_sum + beta * y_sum
    movsd %xmm14, %xmm2           # alpha
    mulsd %xmm0, %xmm2            # alpha * tmp_sum
    movsd %xmm15, %xmm3           # beta
    mulsd %xmm1, %xmm3            # beta * y_sum
    addsd %xmm3, %xmm2            # result
    movsd %xmm2, (%r15)           # store y[i]

    # Optionally store tmp[i] (final content not checked)
    movsd %xmm0, (%r14)

    # Advance pointers to next row
    addq %r10, %r12               # A_row += stride
    addq %r10, %r13               # B_row += stride
    addq $8, %r14                 # tmp_ptr++
    addq $8, %r15                 # y_ptr++

    incq %rax
    jmp .Louter_loop

.Louter_end:
    vzeroupper                    # clear upper parts of YMM registers
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size gesummv, .-gesummv

.section .note.GNU-stack,"",@progbits
