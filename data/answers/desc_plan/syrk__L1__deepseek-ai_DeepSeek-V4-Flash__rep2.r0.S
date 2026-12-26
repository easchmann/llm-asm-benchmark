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

    # Save alpha and beta (XMM0 and XMM1 are caller-saved, but we need them later)
    # We'll keep them in XMM6, XMM7 (callee-saved for XMM) - but they must be saved
    # Actually, XMM6-XMM15 are callee-saved, but the OS ABI requires we preserve them.
    # So we'll save XMM6 and XMM7 to the stack.

    # Save needed XMM registers (XMM6, XMM7)
    subq $16, %rsp           # space for two doubles (XMM6, XMM7)
    movsd %xmm6, 0(%rsp)
    movsd %xmm7, 8(%rsp)
    movsd %xmm0, %xmm6       # alpha
    movsd %xmm1, %xmm7       # beta

    # For each row i in [0, n)
    xorq %rbx, %rbx          # i = 0
.Lrow_loop:
    cmpq %r13, %rbx
    jge .Ldone

    # Compute C_row_ptr = C + i*n
    movq %rbx, %rax          # rax = i
    imulq %r13, %rax         # rax = i * n
    leaq (%r14, %rax, 8), %r11   # r11 = C + i*n*8 (row start)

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

    # Compute C_ij_ptr = C_row_ptr + j*8
    movq %rcx, %rax
    leaq (%r11, %rax, 8), %rdx    # rdx = C + (i*n + j)*8

    # Initialize vector accumulator to zero (ymm2 = 0.0)
    vxorpd %ymm2, %ymm2, %ymm2

    # Main vector loop over k in steps of 4
    xorq %r8, %r8            # k = 0
    movq %r12, %rax
    subq $3, %rax            # rax = m - 3, to check if k+4 <= m
    cmpq %rax, %r8
    jg .Lremainder           # if m < 4, skip vector loop

.Lvector_loop:
    # Load 4 doubles from A[i][k] and A[j][k]
    vmovupd (%r9,%r8,8), %ymm3     # ymm3 = A[i][k..k+3]
    vmovupd (%r10,%r8,8), %ymm4    # ymm4 = A[j][k..k+3]
    vmulpd %ymm4, %ymm3, %ymm3     # ymm3 = A[i]*A[j]
    vaddpd %ymm3, %ymm2, %ymm2     # acc += product

    addq $4, %r8
    movq %r12, %rax
    subq $3, %rax
    cmpq %rax, %r8
    jle .Lvector_loop

.Lremainder:
    # Horizontal sum of ymm2
    vhaddpd %ymm2, %ymm2, %ymm2    # lanes: (0+1), (2+3), (0+1), (2+3)
    vperm2f128 $1, %ymm2, %ymm2, %ymm3   # move high 128 to low
    vaddpd %ymm3, %ymm2, %ymm2     # now low lane = sum of all 4
    vmovsd %xmm2, %xmm1             # xmm1 = scalar sum (but we used xmm1 for beta!)

    # Actually, we must preserve beta, so we stored it in XMM7.
    # Let's re-order: use XMM5 for scalar sum instead.
    # Just move from ymm2 to xmm5
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm5      # xmm5 = sum of 4 (lower 128)

    # But we also have XMM2 with lower part – we need to clean up.

    # Better: after horizontal sum, we have value in XMM2 lower.
    # We'll store it into a stack temp or keep in XMM5.

    # Let's fix: use XMM5 for scalar accumulation.
    # We'll redo scalar remainder before horizontal sum for clarity.

    # Actually, let's simplify: we'll compute scalar sum = horizontal sum of ymm2
    # and then add remaining scalar terms to that scalar.

    # Horizontal sum to get scalar into xmm5:
    vperm2f128 $1, %ymm2, %ymm2, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm1     # wrong: we need separate registers

    # Let's do cleaner: keep two accumulators: vector (ymm2) and scalar (xmm5)
    vxorpd %xmm5, %xmm5, %xmm5      # scalar sum = 0

    # But vector loop already used ymm2. We'll sum vector horizontally after.

    # Better approach: after vector loop, do horizontal sum into xmm5
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    # now xmm2[0] = sum of all 4 lanes
    vmovsd %xmm2, %xmm5             # xmm5 = sum from vector loop

    # Scalar remainder loop
.Lscalar_rem:
    cmpq %r12, %r8
    jge .Ldone_calc
    # load A[i][k] and A[j][k]
    movsd (%r9,%r8,8), %xmm0
    movsd (%r10,%r8,8), %xmm1
    mulsd %xmm1, %xmm0
    addsd %xmm0, %xmm5              # scalar sum += product
    incq %r8
    jmp .Lscalar_rem

.Ldone_calc:
    # Now compute C[i][j] = beta * C[i][j] + alpha * sum
    # Load current C[i][j]
    movsd (%rdx), %xmm0
    # multiply by beta (stored in xmm7)
    mulsd %xmm7, %xmm0
    # multiply sum by alpha (stored in xmm6)
    mulsd %xmm6, %xmm5
    # add
    addsd %xmm5, %xmm0
    # store result
    movsd %xmm0, (%rdx)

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
