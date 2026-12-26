.globl atax
.text
.p2align 4
atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
    pushq %r12

    # zero y[0..n-1]
    xorpd %xmm0, %xmm0
    xorq %rax, %rax
.zero_y_loop:
    cmpq %rsi, %rax
    jge .zero_y_done
    movsd %xmm0, (%r8,%rax,8)
    incq %rax
    jmp .zero_y_loop
.zero_y_done:

    testq %rdi, %rdi
    jz .done
    testq %rsi, %rsi
    jz .done

    xorq %r10, %r10    # i = 0
.i_loop:
    cmpq %rdi, %r10
    jge .done

    # row pointer = A + i*n*8
    movq %r10, %rax
    imulq %rsi, %rax
    leaq (%rdx,%rax,8), %r11   # r11 = row pointer

    # compute tmp[i] = sum_j A[i,j]*x[j]
    vxorpd %ymm1, %ymm1, %ymm1   # accumulator vector
    xorq %rax, %rax              # j = 0

    movq %rsi, %r12
    andq $-4, %r12                # n rounded down to multiple of 4

.j_loop1_vec:
    cmpq %r12, %rax
    jge .j_loop1_vec_done
    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm3, %ymm1, %ymm1
    addq $4, %rax
    jmp .j_loop1_vec

.j_loop1_vec_done:
    # horizontal sum of ymm1 into xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vmovsd %xmm1, %xmm1, %xmm0   # xmm0 = partial sum

.j_loop1_scalar:
    cmpq %rsi, %rax
    jge .j_loop1_done
    movsd (%r11,%rax,8), %xmm2
    movsd (%rcx,%rax,8), %xmm3
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0
    incq %rax
    jmp .j_loop1_scalar

.j_loop1_done:
    movsd %xmm0, (%r9,%r10,8)   # tmp[i] = xmm0

    # broadcast tmp[i] to ymm4
    vmovddup %xmm0, %xmm4
    vinsertf128 $1, %xmm4, %ymm4, %ymm4

    # y[j] += A[i,j] * tmp[i]
    xorq %rax, %rax

.j_loop2_vec:
    cmpq %r12, %rax
    jge .j_loop2_vec_done
    vmovupd (%r11,%rax,8), %ymm2
    vmulpd %ymm4, %ymm2, %ymm2
    vmovupd (%r8,%rax,8), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rax,8)
    addq $4, %rax
    jmp .j_loop2_vec

.j_loop2_vec_done:
.j_loop2_scalar:
    cmpq %rsi, %rax
    jge .j_loop2_done
    movsd (%r11,%rax,8), %xmm2
    mulsd %xmm0, %xmm2
    addsd (%r8,%rax,8), %xmm2
    movsd %xmm2, (%r8,%rax,8)
    incq %rax
    jmp .j_loop2_scalar

.j_loop2_done:
    incq %r10
    jmp .i_loop

.done:
    popq %r12
    vzeroupper
    ret
