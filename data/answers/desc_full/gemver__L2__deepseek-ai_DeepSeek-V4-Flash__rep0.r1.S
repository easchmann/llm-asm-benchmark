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

    # Load remaining arguments from stack
    movq    16(%rbp), %r8     # w
    movq    24(%rbp), %r9     # x
    movq    32(%rbp), %rdi    # y
    movq    40(%rbp), %rsi    # z

    # Save these in callee-saved for later use
    pushq   %rsi              # z
    pushq   %rdi              # y
    pushq   %r9               # x
    pushq   %r8               # w
    pushq   %r10              # v2
    pushq   %rbx              # u2
    pushq   %r14              # v1
    pushq   %r13              # u1

    # Allocate temporary vector of size n*8 (aligned to 16)
    movq    %r15, %rax
    imulq   $8, %rax, %rax
    subq    %rax, %rsp
    andq    $-16, %rsp        # align stack to 16 bytes
    movq    %rsp, %r11        # temp pointer

    # Step 1: A = A + u1*v1^T + u2*v2^T
    xorl    %ecx, %ecx        # i = 0
outer_loop1:
    cmpq    %r15, %rcx
    jge     end_outer1

    movsd   (%r13,%rcx,8), %xmm0  # u1[i]
    movsd   (%rbx,%rcx,8), %xmm1  # u2[i]
    vbroadcastsd %xmm0, %ymm2     # broadcast u1[i]
    vbroadcastsd %xmm1, %ymm3     # broadcast u2[i]

    leaq    (%r12,%rcx,8), %rax   # row i of A (element (i,0))
    shlq    $3, %rcx             # rcx = i*8 (since we already have row offset)
    addq    %rcx, %rax           # now rax = A + i*n*8 + i*8 ?? -- fix this differently below

    # Actually: row i starts at A + i*n*8.  We'll compute inside inner loop.
    xorl    %edx, %edx        # j = 0
inner_loop1:
    cmpq    %r15, %rdx
    jge     end_inner1

    # Compute idx = i*n + j
    movq    %rcx, %rsi        # i (restored)
    movq    %r15, %rax
    imulq   %rsi, %rax        # i*n
    addq    %rdx, %rax        # i*n + j
    leaq    (%r12,%rax,8), %rax   # &A[i*n+j]

    vmovupd (%rax), %ymm4     # A[i*n+j..j+3]
    vmovupd (%r14,%rdx,8), %ymm5   # v1[j..j+3]
    vmovupd (%r10,%rdx,8), %ymm6   # v2[j..j+3]

    vmulpd  %ymm2, %ymm5, %ymm7    # u1[i]*v1[j]
    vaddpd  %ymm7, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm6, %ymm7    # u2[i]*v2[j]
    vaddpd  %ymm7, %ymm4, %ymm4

    vmovupd %ymm4, (%rax)

    addq    $4, %rdx               # process 4 doubles per iteration
    jmp     inner_loop1
end_inner1:
    incq    %rcx
    jmp     outer_loop1
end_outer1:

    # Step 2: x = x + beta*A^T*y + z
    movsd   -16(%rbp), %xmm15      # beta
    vbroadcastsd %xmm15, %ymm14

    # Compute temp = A^T * y
    xorl    %ecx, %ecx
outer_loop2:
    cmpq    %r15, %rcx
    jge     end_outer2

    vxorpd  %ymm0, %ymm0, %ymm0    # sum = 0
    xorl    %edx, %edx
inner_loop2:
    cmpq    %r15, %rdx
    jge     end_inner2

    # A[j*n + i] * y[j]
    movq    %rdx, %rax
    imulq   %r15, %rax
    addq    %rcx, %rax
    leaq    (%r12,%rax,8), %rax
    vmovupd (%rax), %ymm1   # A[j*n+i..+3]

    # y pointer is at 24(%rbp) – yes it's saved
    movq    24(%rbp), %rsi
    vmovupd (%rsi,%rdx,8), %ymm3   # y[j..j+3]
    vmulpd  %ymm1, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $4, %rdx
    jmp     inner_loop2
end_inner2:
    vmovupd %ymm0, (%r11,%rcx,8)   # temp[i] = sum
    incq    %rcx
    jmp     outer_loop2
end_outer2:

    # Now x = x + beta*temp + z
    movq    24(%rbp), %r9          # x
    movq    40(%rbp), %rsi         # z
    xorl    %ecx, %ecx
loop3:
    cmpq    %r15, %rcx
    jge     end_loop3
    vmovupd (%r9,%rcx,8), %ymm0    # x[i]
    vmovupd (%r11,%rcx,8), %ymm1   # temp[i]
    vmulpd  %ymm14, %ymm1, %ymm1   # beta*temp[i]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rsi,%rcx,8), %ymm1   # z[i]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rcx,8)    # store x[i]
    addq    $4, %rcx
    jmp     loop3
end_loop3:

    # Step 3: w = w + alpha*A*x
    movsd   -8(%rbp), %xmm15       # alpha
    vbroadcastsd %xmm15, %ymm14

    # Compute A*x into temp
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
    vmovupd (%rax), %ymm1   # A[i*n+j..]
    movq    24(%rbp), %rsi  # x
    vmovupd (%rsi,%rdx,8), %ymm2    # x[j..]
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    addq    $4, %rdx
    jmp     inner_loop3
end_inner3:
    vmovupd %ymm0, (%r11,%rcx,8)   # temp[i] = (A*x)[i]
    incq    %rcx
    jmp     outer_loop3
end_outer3:

    # w = w + alpha*temp
    movq    16(%rbp), %r8          # w
    xorl    %ecx, %ecx
loop4:
    cmpq    %r15, %rcx
    jge     end_loop4
    vmovupd (%r8,%rcx,8), %ymm0    # w[i]
    vmovupd (%r11,%rcx,8), %ymm1   # temp[i]
    vmulpd  %ymm14, %ymm1, %ymm1   # alpha*temp[i]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rcx,8)
    addq    $4, %rcx
    jmp     loop4
end_loop4:

    # Clean up stack: first free temp allocation
    movq    %r15, %rax
    imulq   $8, %rax, %rax
    addq    %rax, %rsp

    # Restore callee-saved registers (reverse order of pushes)
    popq    %r13              # u1
    popq    %r14              # v1
    popq    %rbx              # u2
    popq    %r10              # v2
    popq    %r8               # w
    popq    %r9               # x
    popq    %rdi              # y
    popq    %rsi              # z

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size gemver, .-gemver
