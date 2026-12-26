    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %r15        # n
    movsd   %xmm0, -8(%rbp)   # alpha
    movsd   %xmm1, -16(%rbp)  # beta
    movq    %rsi, %r12        # A
    movq    %rdx, %r13        # u1
    movq    %rcx, %r14        # v1
    movq    %r8, %rbx        # u2
    movq    %r9, %r10        # v2

    # Load remaining args from stack
    movq    16(%rbp), %r8     # w
    movq    24(%rbp), %r9     # x
    movq    32(%rbp), %rdi    # y
    movq    40(%rbp), %rsi    # z
    # Store them in callee-saved
    movq    %r8,  -24(%rbp)   # w
    movq    %r9,  -32(%rbp)   # x
    movq    %rdi, -40(%rbp)   # y
    movq    %rsi, -48(%rbp)   # z

    # Allocate temp vector of size n*8, aligned to 16
    movq    %r15, %rax
    imulq   $8, %rax, %rax
    subq    %rax, %rsp
    andq    $-16, %rsp
    movq    %rsp, %r11        # temp pointer

    # Step 1: A = A + u1*v1^T + u2*v2^T
    xorl    %ecx, %ecx        # i = 0
outer_loop1:
    cmpq    %r15, %rcx
    jge     end_outer1

    movsd   (%r13,%rcx,8), %xmm0  # u1[i]
    movsd   (%rbx,%rcx,8), %xmm1  # u2[i]
    vbroadcastsd %xmm0, %ymm2
    vbroadcastsd %xmm1, %ymm3

    # compute row pointer: A + i*n
    movq    %rcx, %rax
    imulq   %r15, %rax
    leaq    (%r12,%rax,8), %rax

    xorl    %edx, %edx        # j = 0
inner_loop1:
    cmpq    %r15, %rdx
    jge     end_inner1

    # idx = i*n + j
    movq    %rcx, %rsi
    imulq   %r15, %rsi
    addq    %rdx, %rsi
    leaq    (%r12,%rsi,8), %rsi

    vmovupd (%rsi), %ymm4
    vmovupd (%r14,%rdx,8), %ymm5   # v1[j..]
    vmovupd (%r10,%rdx,8), %ymm6   # v2[j..]

    vmulpd  %ymm2, %ymm5, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm6, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4

    vmovupd %ymm4, (%rsi)

    addq    $4, %rdx
    jmp     inner_loop1
end_inner1:
    incq    %rcx
    jmp     outer_loop1
end_outer1:

    # Step 2: x = x + beta*A^T*y + z
    movsd   -16(%rbp), %xmm15
    vbroadcastsd %xmm15, %ymm14

    xorl    %ecx, %ecx
outer_loop2:
    cmpq    %r15, %rcx
    jge     end_outer2

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx
inner_loop2:
    cmpq    %r15, %rdx
    jge     end_inner2

    # A[j*n + i]
    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rcx, %rax
    leaq    (%r12,%rax,8), %rax
    vmovupd (%rax), %ymm1

    movq    -40(%rbp), %rsi   # y
    vmovupd (%rsi,%rdx,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $4, %rdx
    jmp     inner_loop2
end_inner2:
    vmovupd %ymm0, (%r11,%rcx,8)
    incq    %rcx
    jmp     outer_loop2
end_outer2:

    # x = x + beta*temp + z
    movq    -32(%rbp), %r9
    movq    -48(%rbp), %rsi
    xorl    %ecx, %ecx
loop3:
    cmpq    %r15, %rcx
    jge     end_loop3
    vmovupd (%r9,%rcx,8), %ymm0
    vmovupd (%r11,%rcx,8), %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rsi,%rcx,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rcx,8)
    addq    $4, %rcx
    jmp     loop3
end_loop3:

    # Step 3: w = w + alpha*A*x
    movsd   -8(%rbp), %xmm15
    vbroadcastsd %xmm15, %ymm14

    xorl    %ecx, %ecx
outer_loop3:
    cmpq    %r15, %rcx
    jge     end_outer3

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx
inner_loop3:
    cmpq    %r15, %rdx
    jge     end_inner3

    movq    %rcx, %rax
    imulq   %r15, %rax
    addq    %rdx, %rax
    leaq    (%r12,%rax,8), %rax
    vmovupd (%rax), %ymm1

    movq    -32(%rbp), %rsi  # x
    vmovupd (%rsi,%rdx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    addq    $4, %rdx
    jmp     inner_loop3
end_inner3:
    vmovupd %ymm0, (%r11,%rcx,8)
    incq    %rcx
    jmp     outer_loop3
end_outer3:

    # w = w + alpha*temp
    movq    -24(%rbp), %r8
    xorl    %ecx, %ecx
loop4:
    cmpq    %r15, %rcx
    jge     end_loop4
    vmovupd (%r8,%rcx,8), %ymm0
    vmovupd (%r11,%rcx,8), %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rcx,8)
    addq    $4, %rcx
    jmp     loop4
end_loop4:

    # Deallocate temp
    movq    %r15, %rax
    imulq   $8, %rax, %rax
    addq    %rax, %rsp

    # Restore callee-saved regs
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size gemver, .-gemver
