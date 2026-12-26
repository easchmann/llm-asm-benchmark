.globl syrk
.section .text

syrk:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments (System V)
    # rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
    movq %rdi, %r13          # r13 = n
    movq %rsi, %r12          # r12 = m
    movq %rdx, %r14          # r14 = C base
    movq %rcx, %r15          # r15 = A base

    # Save XMM6 and XMM7 (callee-saved)
    subq $16, %rsp
    movsd %xmm6, 0(%rsp)
    movsd %xmm7, 8(%rsp)
    movsd %xmm0, %xmm6       # alpha
    movsd %xmm1, %xmm7       # beta

    # For each row i in [0, n)
    xorq %rbx, %rbx          # i = 0
.Lrow_loop:
    cmpq %r13, %rbx
    jge .Ldone

    # Compute C_row_ptr = C + i*n*8
    movq %rbx, %rax
    imulq %r13, %rax         # rax = i * n
    leaq (%r14, %rax, 8), %r11   # r11 = C + i*n*8

    # Compute A_i_ptr = A + i*m*8
    movq %rbx, %rax
    imulq %r12, %rax         # rax = i*m
    leaq (%r15, %rax, 8), %r9    # r9 = A_i_ptr

    # For each column j in [0, i]
    xorq %rcx, %rcx          # j = 0
.Lcol_loop:
    cmpq %rbx, %rcx
    jg .Lnext_row            # if j > i, move to next row

    # Compute A_j_ptr = A + j*m*8
    movq %rcx, %rax
    imulq %r12, %rax         # rax = j*m
    leaq (%r15, %rax, 8), %r10   # r10 = A_j_ptr

    # Compute C_ij_ptr = C_row_ptr + j*8 (r11 + j*8)
    leaq (%r11, %rcx, 8), %rdx    # rdx = C + (i*n + j)*8

    # Initialize vector accumulator to zero (ymm2 = 0.0)
    vxorpd %ymm2, %ymm2, %ymm2

    # Main vector loop over k in steps of 4
    xorq %r8, %r8            # k = 0
    # Check if m >= 4
    cmpq $4, %r12
    jl .Lremainder

.Lvector_loop:
    # Load 4 doubles from A[i][k] and A[j][k]
    vmovupd (%r9,%r8,8), %ymm3     # ymm3 = A[i][k..k+3]
    vmovupd (%r10,%r8,8), %ymm4    # ymm4 = A[j][k..k+3]
    vmulpd %ymm4, %ymm3, %ymm3     # ymm3 = A[i]*A[j]
    vaddpd %ymm3, %ymm2, %ymm2     # acc += product

    addq $4, %r8
    # Continue if k+4 <= m
    movq %r8, %rax
    addq $4, %rax            # rax = k+4
    cmpq %r12, %rax
    jle .Lvector_loop

.Lremainder:
    # Horizontal sum of ymm2 (4 doubles) -> scalar in xmm5
    # Step 1: add low and high 128-bit halves
    vextractf128 $1, %ymm2, %xmm3   # xmm3 = upper half
    vaddpd %xmm3, %xmm2, %xmm2      # xmm2 = low + high (2 doubles)
    # Step 2: horizontal add within the 128-bit lane
    vhaddpd %xmm2, %xmm2, %xmm2     # xmm2[0] = sum of both
    # Move result from xmm2[0] to xmm5 using vmovapd
    vmovapd %xmm2, %xmm5            # xmm5 = sum from vector loop

    # Scalar remainder loop (0..3 iterations)
.Lscalar_rem:
    cmpq %r12, %r8
    jge .Ldone_calc
    # load A[i][k] and A[j][k] as scalars
    movsd (%r9,%r8,8), %xmm0
    movsd (%r10,%r8,8), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm5              # scalar sum += product
    incq %r8
    jmp .Lscalar_rem

.Ldone_calc:
    # Now compute C[i][j] = beta * C[i][j] + alpha * sum
    # Load current C[i][j] into xmm0
    movsd (%rdx), %xmm0
    mulsd %xmm7, %xmm0              # beta * C[i][j]
    mulsd %xmm6, %xmm5              # alpha * sum
    addsd %xmm5, %xmm0              # beta*C + alpha*sum
    movsd %xmm0, (%rdx)             # store result

    # next j
    incq %rcx
    jmp .Lcol_loop

.Lnext_row:
    # next i
    incq %rbx
    jmp .Lrow_loop

.Ldone:
    # Restore XMM registers
    movsd 0(%rsp), %xmm6
    movsd 8(%rsp), %xmm7
    addq $16, %rsp

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
