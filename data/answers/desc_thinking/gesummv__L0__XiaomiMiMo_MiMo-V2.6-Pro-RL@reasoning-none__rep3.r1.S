.globl gesummv

# System V Argument Passing (x86-64 Linux):
# rdi: n      (long)
# xmm0: alpha (double)
# xmm1: beta  (double)
# rsi: A     (const double *)
# rdx: B     (const double *)
# rcx: tmp   (double *)
# r8:  x     (const double *)
# r9:  y     (double *)

.text
gesummv:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    testq %rdi, %rdi
    jle .Lend

    movq %rsi, %rbx      # rbx = A row pointer
    movq %rdx, %rbp      # rbp = B row pointer
    movq %r8,  %r12      # r12 = x base
    movq %rcx, %r14      # r14 = tmp base
    movq %r9,  %r15      # r15 = y base

    # Broadcast alpha and beta into YMM registers (vbroadcastsd)
    vbroadcastsd %xmm0, %ymm6   # ymm6 = 4x alpha
    vbroadcastsd %xmm1, %ymm7   # ymm7 = 4x beta
    
    xorq %r10, %r10      # i = 0

.Louter_loop:
    xorpd %xmm4, %xmm4   # acc_tmp scalar
    xorpd %xmm5, %xmm5   # acc_y scalar

    vxorpd %ymm0, %ymm0, %ymm0 # v_acc_tmp
    vxorpd %ymm1, %ymm1, %ymm1 # v_acc_y

    xorq %r11, %r11      # j = 0

.Linner_vector:
    movq %rdi, %r13
    subq %r11, %r13
    cmpq $4, %r13
    jl .Linner_scalar_prep

    vmovupd (%r12, %r11, 8), %ymm2 # x[j..j+3]
    vmovupd (%rbx, %r11, 8), %ymm3 # A[i, j..j+3]
    vmulpd %ymm3, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    vmovupd (%rbp, %r11, 8), %ymm3 # B[i, j..j+3]
    vmulpd %ymm3, %ymm2, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1

    addq $4, %r11

    jmp .Linner_vector

.Linner_scalar_prep:
    # Tail scalar iteration
    testq %r13, %r13
    jle .Lmerge

.Linner_scalar:
    movsd (%r12, %r11, 8), %xmm2 # x[j]

    movsd (%rbx, %r11, 8), %xmm3 # A[..]
    mulsd %xmm2, %xmm3
    addsd %xmm4, %xmm3
    movapd %xmm3, %xmm4

    movsd (%rbp, %r11, 8), %xmm3 # B[..]
    mulsd %xmm2, %xmm3
    addsd %xmm5, %xmm3
    movapd %xmm3, %xmm5

    incq %r11
    cmpq %rdi, %r11
    jl .Linner_scalar

.Lmerge:
    # Horizontal sum of %ymm0 => %xmm4
    vextractf128 $1, %ymm0, %xmm3  # High 128 bits into xmm3
    vaddpd %xmm3, %xmm0, %xmm3     # Merge 128-bit parts
    vpxor %xmm2, %xmm2, %xmm2      # Zero xmm2
    vshufpd $1, %xmm3, %xmm2, %xmm2 # hmm reset

    # Actually just use vhaddpd for 128-bit part in xmm3 + xmm3
    vhaddpd %xmm3, %xmm3, %xmm3    # Sum horizontally
    addsd %xmm3, %xmm4

    # Horizontal sum of %ymm1 => %xmm5
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm3, %ymm1, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    addsd %xmm3, %xmm5

    # y[i] = alpha * tmp[i] + beta * y[i]
    mulsd %xmm6, %xmm4   # alpha * tmp
    mulsd %xmm7, %xmm5   # beta * y
    addsd %xmm5, %xmm4

    movsd %xmm4, (%r15, %r10, 8)

    # Update row pointers
    addq %rdi, %rbx
    addq %rdi, %rbp

    incq %r10
    cmpq %rdi, %r10
    jl .Louter_loop

.Lend:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .note.GNU-stack,"",@progbits
