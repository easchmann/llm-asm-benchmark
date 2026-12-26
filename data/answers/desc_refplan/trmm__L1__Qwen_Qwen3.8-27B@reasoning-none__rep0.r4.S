    .text
    .globl trmm
    .type trmm, @function
trmm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # Save arguments
    movq    %rdi, %r13          # r13 = m
    movq    %rsi, %r14          # r14 = n
    movq    %rdx, %r11          # r11 = A
    movq    %rcx, %r10          # r10 = B
    # alpha is in xmm0

    # Compute n & ~3 for vector part
    movq    %r14, %r12
    andq    $-4, %r12           # r12 = n & -4 (largest multiple of 4 <= n)

    # Broadcast alpha to ymm0
    vmovddup %xmm0, %xmm0       # broadcast low double to both 64-bit lanes of xmm0
    vinserti128 $1, %xmm0, %xmm0, %ymm0  # extend to ymm0 (all 4 lanes)

    # i = 0
    xorl    %r9d, %r9d          # r9 = i

.Louter:
    cmpq    %r13, %r9
    jge     .Ldone

    # r8 = B + i*n*8 (row i of B, as byte pointer)
    movq    %r14, %rax
    imulq   %r9, %rax
    leaq    0(,%rax,8), %rax
    addq    %r10, %rax
    movq    %rax, %r8           # r8 = &B[i][0]

    # k-loop: k from i+1 to m-1
    leaq    1(%r9), %r15        # r15 = k

    # A pointer: A + ((i+1)*m + i)*8
    movq    %r13, %rax
    imulq   %r15, %rax
    addq    %r9, %rax
    leaq    0(,%rax,8), %rax
    addq    %r11, %rax          # rax = &A[i+1][i]

    # B row k pointer: B + (i+1)*n*8
    movq    %r14, %rdx
    imulq   %r15, %rdx
    leaq    0(,%rdx,8), %rdx
    addq    %r10, %rdx          # rdx = &B[i+1][0]

    # Strides
    movq    %r13, %rcx
    leaq    0(,%rcx,8), %rcx    # rcx = m*8 (A row stride)
    movq    %r14, %rbx
    leaq    0(,%rbx,8), %rbx    # rbx = n*8 (B row stride)

    # Accumulator for vector part: ymm3 = B[i][0..3]
    vmovupd (%r8), %ymm3

.Lk_loop:
    cmpq    %r13, %r15
    jge     .Lk_loop_done

    # Load A[k][i] and broadcast to ymm2
    vmovsd  (%rax), %xmm2
    vmovddup %xmm2, %xmm2
    vinserti128 $1, %xmm2, %xmm2, %ymm2

    # Vector part: B[i][j] += A[k][i] * B[k][j] for j in [0, r12)
    vmovupd (%rdx), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    # Advance pointers
    addq    %rcx, %rax          # A pointer += m*8
    addq    %rbx, %rdx          # B row k pointer += n*8
    addq    $1, %r15            # k++

    jmp     .Lk_loop

.Lk_loop_done:
    # Scale row i by alpha: B[i][j] = alpha * B[i][j] for vector part
    vmulpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8)

    # Scalar tail: columns j from r12 to n-1
    movq    %r12, %r15          # r15 = j

.Lscalar_tail:
    cmpq    %r14, %r15
    jge     .Lscalar_done

    # Load B[i][j] into xmm3
    movq    %r14, %rax
    imulq   %r9, %rax
    addq    %r15, %rax
    leaq    0(,%rax,8), %rax
    addq    %r10, %rax
    vmovsd  (%rax), %xmm3

    # Accumulate sum over k from i+1 to m-1
    leaq    1(%r9), %rax        # rax = k = i+1

.Lscalar_k_loop:
    cmpq    %r13, %rax
    jge     .Lscalar_k_done

    # A[k][i]
    movq    %r13, %rdx
    imulq   %rax, %rdx
    addq    %r9, %rdx
    leaq    0(,%rdx,8), %rdx
    addq    %r11, %rdx
    vmovsd  (%rdx), %xmm1

    # B[k][j]
    movq    %r14, %rcx
    imulq   %rax, %rcx
    addq    %r15, %rcx
    leaq    0(,%rcx,8), %rcx
    addq    %r10, %rcx
    vmovsd  (%rcx), %xmm2

    # product = A[k][i] * B[k][j]
    vmulsd  %xmm2, %xmm1, %xmm1

    # sum += product
    vaddsd  %xmm1, %xmm3, %xmm3

    addq    $1, %rax             # k++
    jmp     .Lscalar_k_loop

.Lscalar_k_done:
    # Scale by alpha
    vmulsd  %xmm0, %xmm3, %xmm3

    # Store back to B[i][j]
    movq    %r14, %rax
    imulq   %r9, %rax
    addq    %r15, %rax
    leaq    0(,%rax,8), %rax
    addq    %r10, %rax
    vmovsd  %xmm3, (%rax)

    addq    $1, %r15             # j++
    jmp     .Lscalar_tail

.Lscalar_done:
    # Advance i
    addq    $1, %r9
    jmp     .Louter

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size trmm, .-trmm
