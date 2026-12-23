.text
.globl gesummv
gesummv:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save xmm6 and xmm7 (callee-saved in SysV)
    subq $32, %rsp
    vmovupd %xmm6, (%rsp)
    vmovupd %xmm7, 16(%rsp)

    # Move arguments to callee-saved registers
    movq %rdi, %rbx          # n
    movq %rsi, %r12          # A
    movq %rdx, %r13          # B
    movq %rcx, %r14          # tmp
    movq %r9, %r15           # y
    # r8 = x stays as is
    vmovupd %xmm0, %xmm6     # alpha
    vmovupd %xmm1, %xmm7     # beta

    xorq %rax, %rax          # i = 0
outer_loop:
    cmpq %rbx, %rax
    jge done

    # row_offset = i * n * 8
    movq %rax, %r10
    imulq %rbx, %r10
    shlq $3, %r10

    # A_row = A + row_offset
    leaq (%r12,%r10), %rsi
    # B_row = B + row_offset
    leaq (%r13,%r10), %rdx
    # x_ptr = x
    movq %r8, %rdi

    # Initialize vector accumulators to zero
    vxorpd %ymm0, %ymm0, %ymm0   # sum_A vector
    vxorpd %ymm1, %ymm1, %ymm1   # sum_B vector

    xorq %rcx, %rcx              # j = 0

    # Check if enough for vector loop (at least 4)
    movq %rbx, %r11
    subq %rcx, %r11
    cmpq $4, %r11
    jl vector_done

vector_loop:
    vmovupd (%rsi,%rcx,8), %ymm2   # A[i][j..j+3]
    vmovupd (%rdi,%rcx,8), %ymm3   # x[j..j+3]
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm0, %ymm2, %ymm0

    vmovupd (%rdx,%rcx,8), %ymm4   # B[i][j..j+3]
    vmulpd %ymm4, %ymm3, %ymm4
    vaddpd %ymm1, %ymm4, %ymm1

    addq $4, %rcx
    movq %rbx, %r11
    subq %rcx, %r11
    cmpq $4, %r11
    jge vector_loop

vector_done:
    # Reduce ymm0 (sum_A) to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd %xmm0, %xmm2, %xmm0
    vpermilpd $1, %xmm0, %xmm2
    vaddsd %xmm0, %xmm2, %xmm0

    # Reduce ymm1 (sum_B) to scalar in xmm1
    vextractf128 $1, %ymm1, %xmm3
    vaddpd %xmm1, %xmm3, %xmm1
    vpermilpd $1, %xmm1, %xmm3
    vaddsd %xmm1, %xmm3, %xmm1

scalar_tail:
    cmpq %rbx, %rcx
    jge finish_row

    vmovsd (%rsi,%rcx,8), %xmm2
    vmovsd (%rdi,%rcx,8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm0, %xmm2, %xmm0

    vmovsd (%rdx,%rcx,8), %xmm4
    vmulsd %xmm4, %xmm3, %xmm4
    vaddsd %xmm1, %xmm4, %xmm1

    incq %rcx
    jmp scalar_tail

finish_row:
    # store tmp[i] = sum_A
    leaq (%r14,%rax,8), %r10
    vmovsd %xmm0, (%r10)

    # compute y[i] = alpha*sum_A + beta*sum_B
    vmulsd %xmm6, %xmm0, %xmm0
    vmulsd %xmm7, %xmm1, %xmm1
    vaddsd %xmm0, %xmm1, %xmm0

    # store y[i]
    leaq (%r15,%rax,8), %r10
    vmovsd %xmm0, (%r10)

    incq %rax
    jmp outer_loop

done:
    # Restore xmm6 and xmm7
    vmovupd (%rsp), %xmm6
    vmovupd 16(%rsp), %xmm7
    addq $32, %rsp

    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    ret
