.globl atax
.text
.align 16
atax:
    # args: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12      # m
    movq %rsi, %r13      # n
    movq %rdx, %r14      # A
    movq %rcx, %r15      # x
    movq %r8,  %rbx      # y
    movq %r9,  %r10      # tmp  (keep in r10)

    # zero y: y[0..n-1] = 0
    xorq %rax, %rax
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r13, %rcx
    movq %rcx, %rdx
    shrq $2, %rdx            # number of 4-element chunks
    xorq %rax, %rax
.zero_loop_vec:
    testq %rdx, %rdx
    jz .zero_loop_scalar_init
    vmovupd %ymm0, (%rbx,%rax,8)
    addq $4, %rax
    decq %rdx
    jmp .zero_loop_vec
.zero_loop_scalar_init:
    movq %r13, %rcx
.zero_loop_scalar:
    cmpq %rcx, %rax
    jge .zero_done
    movq $0, (%rbx,%rax,8)
    incq %rax
    jmp .zero_loop_scalar
.zero_done:

    # outer loop over i in [0, m)
    xorq %r8, %r8        # i = 0
.outer_loop:
    cmpq %r12, %r8
    jge .done

    # row pointer = A + i*n
    movq %r8, %rax
    imulq %r13, %rax
    leaq (%r14,%rax,8), %r9   # r9 = row pointer (A + i*n)*8 offset... careful: rax*8

    # compute tmp[i] = sum_j row[j]*x[j]
    vxorpd %ymm1, %ymm1, %ymm1   # accumulator vector
    xorq %rcx, %rcx              # j = 0

    movq %r13, %rdx
    movq %rdx, %r11
    shrq $2, %r11                # number of 4-chunks
.sum_vec_loop:
    testq %r11, %r11
    jz .sum_vec_done
    vmovupd (%r9,%rcx,8), %ymm2
    vmovupd (%r15,%rcx,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1
    addq $4, %rcx
    decq %r11
    jmp .sum_vec_loop
.sum_vec_done:
    # horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm5
    vaddpd %xmm5, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, %xmm0, %xmm0
    # scalar tail
.sum_scalar_loop:
    cmpq %r13, %rcx
    jge .sum_scalar_done
    vmovsd (%r9,%rcx,8), %xmm6
    vmovsd (%r15,%rcx,8), %xmm7
    vmulsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm6, %xmm0, %xmm0
    incq %rcx
    jmp .sum_scalar_loop
.sum_scalar_done:
    vmovsd %xmm0, (%r10,%r8,8)   # tmp[i] = sum

    # broadcast tmp[i] into ymm_t for vector multiply
    vbroadcastsd (%r10,%r8,8), %ymm8

    # inner loop: y[j] += A[i][j] * tmp[i]
    xorq %rcx, %rcx
    movq %r13, %rdx
    movq %rdx, %r11
    shrq $2, %r11
.inner_vec_loop:
    testq %r11, %r11
    jz .inner_vec_done
    vmovupd (%r9,%rcx,8), %ymm2      # A[i][j..j+3]
    vmulpd %ymm8, %ymm2, %ymm3       # * tmp[i]
    vmovupd (%rbx,%rcx,8), %ymm4     # y[j..j+3]
    vaddpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rbx,%rcx,8)
    addq $4, %rcx
    decq %r11
    jmp .inner_vec_loop
.inner_vec_done:
.inner_scalar_loop:
    cmpq %r13, %rcx
    jge .inner_scalar_done
    vmovsd (%r9,%rcx,8), %xmm6
    vmulsd %xmm0, %xmm6, %xmm6     # xmm0 still holds tmp[i] scalar value
    vmovsd (%rbx,%rcx,8), %xmm7
    vaddsd %xmm6, %xmm7, %xmm7
    vmovsd %xmm7, (%rbx,%rcx,8)
    incq %rcx
    jmp .inner_scalar_loop
.inner_scalar_done:

    incq %r8
    jmp .outer_loop

.done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
