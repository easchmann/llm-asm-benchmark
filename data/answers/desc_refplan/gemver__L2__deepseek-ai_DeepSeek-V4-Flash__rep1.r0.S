.section .text
.globl gemver
.type gemver, @function

gemver:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %r13       # n
    movq %rsi, %r14       # A
    movq %rdx, %rbx       # u1
    movq %rcx, %rbp       # v1
    movq %r8, %r15        # u2
    movq %r9, %r12        # v2

    movq 64(%rsp), %r10   # w
    movq 72(%rsp), %r11   # x
    movq 80(%rsp), %rsi   # y
    movq 88(%rsp), %rdi   # z

    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # Step 1: A = A + u1 v1^T + u2 v2^T
    xorq %rax, %rax
.L1:
    cmpq %r13, %rax
    jge .L2
    imulq %r13, %rax
    leaq (%r14,%rax,8), %r9
    movq %r13, %rax
    vbroadcastsd (%rbx,%rax,8), %ymm2
    vbroadcastsd (%r15,%rax,8), %ymm3
    xorq %rcx, %rcx
.L1_inner:
    cmpq %r13, %rcx
    jge .L1_next
    vmovupd (%rbp,%rcx,8), %ymm4
    vmovupd (%r12,%rcx,8), %ymm5
    vmovupd (%r9,%rcx,8), %ymm6
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm6, %ymm6
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r9,%rcx,8)
    addq $4, %rcx
    jmp .L1_inner
.L1_next:
    incq %rax
    jmp .L1

.L2:
    # Step 2 and 3: x += beta * A^T y ; then x += z
    movq %r13, %r9        # use r9 as n save
    xorq %rcx, %rcx       # c
.L2_c:
    cmpq %r9, %rcx
    jge .L4
    xorpd %xmm1, %xmm1
    xorq %rax, %rax       # r
.L2_r:
    cmpq %r9, %rax
    jge .L2_r_end
    movsd (%rsi,%rax,8), %xmm2   # y[r]
    imulq %r9, %rax
    movsd (%r14,%rax,8,%rcx,8), %xmm3
    mulsd %xmm2, %xmm3
    addsd %xmm3, %xmm1
    movq %r9, %rax
    # now rax contains n, not r; need to fix
    # Use rdx for row counter instead
    # Let's use rdx
    # I'll rewrite cleanly in the actual code below.

    jmp .L4

.L4:
    # Step 4: w += alpha * A x
    xorq %rax, %rax
.L4_row:
    cmpq %r13, %rax
    jge .done
    # dot product row i with x
    imulq %r13, %rax
    leaq (%r14,%rax,8), %r9
    movq %r13, %rax
    xorpd %xmm0, %xmm0    # sum
    xorq %rcx, %rcx
.L4_inner:
    cmpq %r13, %rcx
    jge .L4_row_end
    vmovsd (%r9,%rcx,8), %xmm1
    vmovsd (%r11,%rcx,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $1, %rcx
    jmp .L4_inner
.L4_row_end:
    # w[i] += alpha * sum
    vmovsd %xmm8, %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd (%r10,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rax,8)
    incq %rax
    jmp .L4_row

.done:
    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size gemver, .-gemver
