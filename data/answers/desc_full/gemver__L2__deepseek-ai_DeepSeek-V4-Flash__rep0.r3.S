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
    subq    $64, %rsp           # Space for saved doubles and alignment

    # Save arguments in callee-saved registers
    movq    %rdi, %r15          # n
    movsd   %xmm0, -48(%rbp)    # alpha
    movsd   %xmm1, -56(%rbp)    # beta
    movq    %rsi, %r12          # A
    movq    %rdx, %r13          # u1
    movq    %rcx, %r14          # v1
    movq    %r8, %rbx           # u2
    movq    %r9, %r10           # v2

    # Load remaining args from stack (at rbp+16 etc)
    movq    16(%rbp), %r8       # w
    movq    24(%rbp), %r9       # x
    movq    32(%rbp), %rdi      # y
    movq    40(%rbp), %rsi      # z
    # Store them in local stack variables
    movq    %r8,  -8(%rbp)      # w
    movq    %r9,  -16(%rbp)     # x
    movq    %rdi, -24(%rbp)     # y
    movq    %rsi, -32(%rbp)     # z

    # Allocate temp vector of size n*8, aligned to 16
    movq    %r15, %rax
    imulq   $8, %rax, %rax
    subq    %rax, %rsp
    andq    $-32, %rsp
    movq    %rsp, %r11          # temp pointer

    # Step 1: A = A + u1*v1^T + u2*v2^T
    xorl    %ecx, %ecx          # i = 0
outer_loop1:
    cmpq    %r15, %rcx
    jge     end_outer1

    vbroadcastsd (%r13,%rcx,8), %ymm2   # u1[i]
    vbroadcastsd (%rbx,%rcx,8), %ymm3   # u2[i]

    # row pointer: A + i*n
    movq    %rcx, %rax
    imulq   %r15, %rax
    shlq    $3, %rax
    addq    %r12, %rax
    movq    %rax, %r8           # row_ptr

    xorl    %edx, %edx          # j = 0
inner_loop1:
    # Check if remaining elements >= 4
    movq    %r15, %rax
    subq    %rdx, %rax
    cmpq    $4, %rax
    jl      scalar_loop1

    # Vector part: process 4 elements
    movq    %r8, %rax
    movq    %rdx, %rsi
    shlq    $3, %rsi
    addq    %rsi, %rax

    vmovupd (%rax), %ymm4
    vmovupd (%r14,%rdx,8), %ymm5   # v1[j..j+3]
    vmovupd (%r10,%rdx,8), %ymm6   # v2[j..j+3]

    vmulpd  %ymm2, %ymm5, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm6, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4

    vmovupd %ymm4, (%rax)
    addq    $4, %rdx
    jmp     inner_loop1

scalar_loop1:
    cmpq    %r15, %rdx
    jge     end_inner1
    # scalar computation
    movq    %r8, %rax
    movq    %rdx, %rsi
    shlq    $3, %rsi
    addq    %rsi, %rax
    vmovsd  (%rax), %xmm4
    vmovsd  (%r14,%rdx,8), %xmm5
    vmovsd  (%r10,%rdx,8), %xmm6
    vmulpd  %xmm2, %xmm5, %xmm7
    vaddpd  %xmm4, %xmm7, %xmm4
    vmulpd  %xmm3, %xmm6, %xmm7
    vaddpd  %xmm4, %xmm7, %xmm4
    vmovsd  %xmm4, (%rax)
    incq    %rdx
    jmp     scalar_loop1

end_inner1:
    incq    %rcx
    jmp     outer_loop1
end_outer1:

    # Step 2: x = x + beta*A^T*y + z
    vbroadcastsd -56(%rbp), %ymm14   # beta

    xorl    %ecx, %ecx
outer_loop2:
    cmpq    %r15, %rcx
    jge     end_outer2

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx
inner_loop2:
    cmpq    %r15, %rdx
    jge     end_inner2

    # A[j*n + i] and A[(j+1)*n + i] etc
    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    addq    %r12, %rax
    vmovsd  (%rax), %xmm1
    vmovsd  -24(%rbp), %xmm2    # y[rdx]
    # Actually need to index y
    movq    -24(%rbp), %rsi
    vmovsd  (%rsi,%rdx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rdx
    jmp     inner_loop2
end_inner2:
    vmovsd  %xmm0, (%r11,%rcx,8)
    incq    %rcx
    jmp     outer_loop2
end_outer2:

    # x = x + beta*temp + z
    movq    -16(%rbp), %r9      # x
    movq    -32(%rbp), %rsi     # z
    xorl    %ecx, %ecx
loop3:
    cmpq    %r15, %rcx
    jge     end_loop3
    vmovsd  (%r9,%rcx,8), %xmm0
    vmovsd  (%r11,%rcx,8), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rsi,%rcx,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rcx,8)
    incq    %rcx
    jmp     loop3
end_loop3:

    # Step 3: w = w + alpha*A*x
    vbroadcastsd -48(%rbp), %ymm14   # alpha

    xorl    %ecx, %ecx
outer_loop3:
    cmpq    %r15, %rcx
    jge     end_outer3

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx
inner_loop3:
    cmpq    %r15, %rdx
    jge     end_inner3

    # A[rcx*n + rdx]
    movq    %rcx, %rax
    imulq   %r15, %rax
    addq    %rdx, %rax
    shlq    $3, %rax
    addq    %r12, %rax
    vmovsd  (%rax), %xmm1
    movq    -16(%rbp), %rsi     # x
    vmovsd  (%rsi,%rdx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rdx
    jmp     inner_loop3
end_inner3:
    vmovsd  %xmm0, (%r11,%rcx,8)
    incq    %rcx
    jmp     outer_loop3
end_outer3:

    # w = w + alpha*temp
    movq    -8(%rbp), %r8       # w
    xorl    %ecx, %ecx
loop4:
    cmpq    %r15, %rcx
    jge     end_loop4
    vmovsd  (%r8,%rcx,8), %xmm0
    vmovsd  (%r11,%rcx,8), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rcx,8)
    incq    %rcx
    jmp     loop4
end_loop4:

    # Deallocate temp
    movq    %r15, %rax
    imulq   $8, %rax, %rax
    addq    %rax, %rsp

    # Restore callee-saved regs
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size gemver, .-gemver
