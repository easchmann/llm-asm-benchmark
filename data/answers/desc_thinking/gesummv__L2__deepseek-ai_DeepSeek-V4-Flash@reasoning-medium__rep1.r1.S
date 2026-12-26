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
    #   rdi = n, xmm0 = alpha, xmm1 = beta,
    #   rcx = A, r8 = B, r9 = tmp,
    #   stack[0] = x, stack[1] = y
    movq %rdi, %r12          # r12 = n
    vmovapd %xmm0, %xmm2     # xmm2 = alpha
    vmovapd %xmm1, %xmm3     # xmm3 = beta
    movq %rcx, %r13          # r13 = A
    movq %r8, %r14           # r14 = B
    movq %r9, %r15           # r15 = tmp

    # Load x and y from stack (after 6 pushes, offsets are 56 and 64)
    movq 56(%rsp), %rbx      # x pointer
    movq 64(%rsp), %rbp      # y pointer

    xorl %r11d, %r11d        # i = 0

.Lrow_loop:
    cmpq %r12, %r11
    jge .Ldone

    # r8 = A + i*n (current A row)
    movq %r13, %rdi
    movq %r11, %rax
    imulq %r12, %rax
    shlq $3, %rax
    addq %rax, %rdi
    movq %rdi, %r8

    # r9 = B + i*n (current B row)
    movq %r14, %rdi
    movq %r11, %rax
    imulq %r12, %rax
    shlq $3, %rax
    addq %rax, %rdi
    movq %rdi, %r9

    # rdx = x base (will be advanced)
    movq %rbx, %rdx

    # Initialize accumulators
    vxorpd %xmm11, %xmm11, %xmm11   # scalar sumA
    vxorpd %xmm12, %xmm12, %xmm12   # scalar sumB
    vxorpd %ymm4, %ymm4, %ymm4      # vector sumA
    vxorpd %ymm5, %ymm5, %ymm5      # vector sumB

    xorl %r10d, %r10d        # j = 0

    # Vectorised dot product (4 doubles per iteration)
    movq %r12, %rcx
    shrq $2, %rcx            # number of 4-element blocks
    testq %rcx, %rcx
    jz .Lremainder

.Lvector_loop:
    vmovupd (%r8), %ymm6     # A[i, j..j+3]
    vmovupd (%r9), %ymm7     # B[i, j..j+3]
    vmovupd (%rdx), %ymm8    # x[j..j+3]
    vmulpd %ymm6, %ymm8, %ymm6
    vmulpd %ymm7, %ymm8, %ymm7
    vaddpd %ymm6, %ymm4, %ymm4
    vaddpd %ymm7, %ymm5, %ymm5
    addq $32, %r8
    addq $32, %r9
    addq $32, %rdx
    addq $4, %r10
    decq %rcx
    jnz .Lvector_loop

    # Horizontal sum of vector accumulators (fix invalid vmovsd)
    vextractf128 $1, %ymm4, %xmm0
    vaddpd %xmm0, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm11, %xmm11

    vextractf128 $1, %ymm5, %xmm0
    vaddpd %xmm0, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vaddsd %xmm5, %xmm12, %xmm12

.Lremainder:
    cmpq %r12, %r10
    jge .Lrow_done

.Lremainder_loop:
    movsd (%r8), %xmm6
    movsd (%r9), %xmm7
    movsd (%rdx), %xmm8
    mulsd %xmm8, %xmm6
    mulsd %xmm8, %xmm7
    addsd %xmm6, %xmm11
    addsd %xmm7, %xmm12
    addq $8, %r8
    addq $8, %r9
    addq $8, %rdx
    incq %r10
    cmpq %r12, %r10
    jl .Lremainder_loop

.Lrow_done:
    # y[i] = alpha * sumA + beta * sumB
    vmulsd %xmm2, %xmm11, %xmm13   # alpha * sumA
    vmulsd %xmm3, %xmm12, %xmm14   # beta  * sumB
    vaddsd %xmm13, %xmm14, %xmm15  # result

    movsd %xmm11, (%r15,%r11,8)     # tmp[i] = sumA
    movsd %xmm15, (%rbp,%r11,8)     # y[i] = result

    incq %r11
    jmp .Lrow_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
