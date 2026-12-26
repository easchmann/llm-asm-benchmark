.globl gesummv
.text

gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Copy arguments to stable registers
    movq %rdi, %rbx          # n
    movq %rsi, %r12          # A
    movq %rdx, %r13          # B
    movq %rcx, %r14          # tmp
    movq %r8, %r15           # x
    # %r9 remains y base

    # Keep alpha and beta scalar in xmm0, xmm1 (we don't call anything)
    # Broadcast for vector inner loop later (unused but harmless)
    vbroadcastsd %xmm0, %ymm7   # alpha broadcast
    vbroadcastsd %xmm1, %ymm8   # beta broadcast

    # Outer loop: for i = 0 .. n-1
    xorl %ecx, %ecx          # i = 0
.Louter_loop:
    cmpq %rbx, %rcx
    jge .Ldone

    # Compute row pointers
    movq %rcx, %rax          # rax = i
    imulq %rbx, %rax         # rax = i * n
    leaq (%r12,%rax,8), %rsi # A_row = A + i*n*8
    leaq (%r13,%rax,8), %rdx # B_row = B + i*n*8
    movq %r15, %r8           # x_ptr = x

    # Zero accumulators
    vxorpd %ymm2, %ymm2, %ymm2   # sumA vector
    vxorpd %ymm3, %ymm3, %ymm3   # sumB vector
    vxorpd %xmm9, %xmm9, %xmm9   # scalar sumA (tail)
    vxorpd %xmm10, %xmm10, %xmm10 # scalar sumB (tail)

    # Inner loop: j = 0
    xorl %edi, %edi
    # Vector part: while (j+3 < n)
.Lvec_loop:
    leaq 3(%rdi), %r11
    cmpq %rbx, %r11
    jge .Lvec_done

    vmovupd (%rsi), %ymm4      # A[j..j+3]
    vmovupd (%rdx), %ymm5      # B[j..j+3]
    vmovupd (%r8), %ymm6       # x[j..j+3]

    vmulpd %ymm6, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm3, %ymm3

    addq $32, %rsi
    addq $32, %rdx
    addq $32, %r8
    addl $4, %edi
    jmp .Lvec_loop

.Lvec_done:
    # Horizontal reduction of ymm2 (sumA)
    vextractf128 $1, %ymm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm4
    vaddpd %xmm4, %xmm2, %xmm2
    vmovsd %xmm2, %xmm9       # scalar sumA part (lower 64 bits)

    # Horizontal reduction of ymm3 (sumB)
    vextractf128 $1, %ymm3, %xmm5
    vaddpd %xmm5, %xmm3, %xmm3
    vpermilpd $1, %xmm3, %xmm5
    vaddpd %xmm5, %xmm3, %xmm3
    vmovsd %xmm3, %xmm10      # scalar sumB part (lower 64 bits)

    # Scalar tail: while (j < n)
.Lscalar_tail:
    cmpq %rbx, %rdi
    jge .Ltail_done

    vmovsd (%rsi), %xmm4
    vmovsd (%rdx), %xmm5
    vmovsd (%r8), %xmm6

    vmulsd %xmm6, %xmm4, %xmm4
    vaddsd %xmm4, %xmm9, %xmm9

    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm10, %xmm10

    addq $8, %rsi
    addq $8, %rdx
    addq $8, %r8
    incq %rdi
    jmp .Lscalar_tail

.Ltail_done:
    # Compute index offset for this row
    movq %rcx, %r11
    imulq %rbx, %r11

    # tmp[i] = sumA
    leaq (%r14,%r11,8), %r10
    vmovsd %xmm9, (%r10)

    # y[i] = alpha * sumA + beta * sumB
    # Use scalar alpha and beta from xmm0, xmm1
    vmovsd %xmm9, %xmm4
    vmulsd %xmm0, %xmm4, %xmm4   # alpha * sumA
    vmovsd %xmm10, %xmm5
    vmulsd %xmm1, %xmm5, %xmm5   # beta * sumB
    vaddsd %xmm5, %xmm4, %xmm4

    # store to y[i]
    leaq (%r9,%r11,8), %r10
    vmovsd %xmm4, (%r10)

    # increment i
    incq %rcx
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
