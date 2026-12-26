.globl atax
.text
.p2align 4
atax:
    # args: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movq %rdi, %r10      # m
    movq %rsi, %r11      # n
    movq %rdx, %r12      # A
    movq %rcx, %r13      # x
    movq %r8,  %r14      # y
    movq %r9,  %r15      # tmp

    # zero y: n doubles
    xorq %rax, %rax
    vxorpd %ymm0, %ymm0, %ymm0
    movq %r11, %rcx
    movq %rcx, %rbx
    shrq $2, %rbx
    xorq %rax, %rax
.zero_loop_vec:
    testq %rbx, %rbx
    jz .zero_loop_rem_setup
    vmovupd %ymm0, (%r14,%rax,8)
    addq $4, %rax
    decq %rbx
    jmp .zero_loop_vec
.zero_loop_rem_setup:
    movq %rcx, %rbx
.zero_loop_rem:
    cmpq %rbx, %rax
    jge .zero_done
    movq $0, (%r14,%rax,8)
    incq %rax
    jmp .zero_loop_rem
.zero_done:

    xorq %r9, %r9        # i = 0
.row_loop:
    cmpq %r10, %r9
    jge .done

    movq %r9, %rax
    imulq %r11, %rax     # i*n
    leaq (%r12,%rax,8), %rdi   # A + i*n  -> row pointer (rdi free now)

    # compute tmp[i] = sum_j A[i][j]*x[j]
    vxorpd %ymm1, %ymm1, %ymm1   # accumulator vector
    xorq %rax, %rax             # j = 0
    movq %r11, %rbx
    shrq $2, %rbx                # n/4
    movq %rbx, %r8               # save vector iterations count
.inner1_vec:
    testq %r8, %r8
    jz .inner1_vec_done
    vmovupd (%rdi,%rax,8), %ymm2
    vmovupd (%r13,%rax,8), %ymm3
    vmulpd %ymm2, %ymm3, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1
    addq $4, %rax
    decq %r8
    jmp .inner1_vec
.inner1_vec_done:
    # horizontal sum of ymm1 into scalar xmm0
    vextractf128 $1, %ymm1, %xmm4
    vaddpd %xmm4, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1   # xmm1[0] = sum

.inner1_rem:
    cmpq %r11, %rax
    jge .inner1_done
    vmovsd (%rdi,%rax,8), %xmm2
    vmovsd (%r13,%rax,8), %xmm3
    vmulsd %xmm3, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    incq %rax
    jmp .inner1_rem
.inner1_done:
    vmovsd %xmm1, (%r15,%r9,8)   # tmp[i] = sum

    # broadcast tmp[i] into ymm5
    vbroadcastsd (%r15,%r9,8), %ymm5
    vmovsd (%r15,%r9,8), %xmm6   # scalar copy for remainder

    # y[j] += A[i][j] * tmp[i]
    xorq %rax, %rax
    movq %r11, %rbx
    shrq $2, %rbx
    movq %rbx, %r8
.inner2_vec:
    testq %r8, %r8
    jz .inner2_vec_done
    vmovupd (%rdi,%rax,8), %ymm2
    vmulpd %ymm5, %ymm2, %ymm2
    vmovupd (%r14,%rax,8), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rax,8)
    addq $4, %rax
    decq %r8
    jmp .inner2_vec
.inner2_vec_done:
.inner2_rem:
    cmpq %r11, %rax
    jge .inner2_done
    vmovsd (%rdi,%rax,8), %xmm2
    vmulsd %xmm6, %xmm2, %xmm2
    vmovsd (%r14,%rax,8), %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r14,%rax,8)
    incq %rax
    jmp .inner2_rem
.inner2_done:

    incq %r9
    jmp .row_loop

.done:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
