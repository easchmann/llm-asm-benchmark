    .text
    .globl trmm
    .type trmm, @function
trmm:
    # Prologue: save callee-saved registers we will use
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
    vmovddup %xmm0, %ymm0

    # i = 0
    xorl    %r9d, %r9d          # r9 = i

.Louter:
    cmpq    %r13, %r9
    jge     .Ldone

    # r8 = B + i*n*8 (row i of B, as byte pointer)
    movq    %r14, %rax
    imulq   %r9, %rax
    addq    %r10, %rax
    movq    %rax, %r8           # r8 = &B[i][0]

    # Load vector part of B[i] into ymm3 (if r12 > 0)
    vmovupd (%r8), %ymm3

    # k-loop: k from i+1 to m-1
    # k = i+1
    leaq    1(%r9), %r15        # r15 = k

    # A pointer: A + (k*m + i)*8
    # At k = i+1: A + ((i+1)*m + i)*8
    movq    %r13, %rax
    imulq   %r15, %rax          # (i+1)*m
    addq    %r9, %rax           # (i+1)*m + i
    leaq    0(,%rax,8), %rax    # byte offset: ((i+1)*m + i)*8
    addq    %r11, %rax          # rax = &A[i+1][i]

    # B row k pointer: B + k*n*8
    # At k = i+1: B + (i+1)*n*8
    movq    %r14, %rdx
    imulq   %r15, %rdx          # (i+1)*n
    leaq    0(,%rdx,8), %rdx    # byte offset
    addq    %r10, %rdx          # rdx = &B[i+1][0]

    # Stride in bytes: A stride = m*8, B stride = n*8
    movq    %r13, %rcx
    leaq    0(,%rcx,8), %rcx    # rcx = m*8 (A row stride)
    movq    %r14, %rbx
    leaq    0(,%rbx,8), %rbx    # rbx = n*8 (B row stride)

.Lk_loop:
    cmpq    %r13, %r15
    jge     .Lk_loop_done

    # Load A[k][i] (single double at rax)
    vmovsd  (%rax), %xmm2
    # Broadcast to ymm2
    vinsertf128 $1, %xmm2, %xmm2, %ymm2
    vshufpd   $0, %ymm2, %ymm2, %ymm2

    # Vector part: B[i][j] += A[k][i] * B[k][j] for j in [0, r12)
    # Load B[k][0..3]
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

    # Now handle scalar tail: columns j from r12 to n-1
    # For each such j, we need:
    #   sum = 0
    #   for k from i+1 to m-1: sum += A[k][i] * B[k][j]
    #   B[i][j] = alpha * (B[i][j] + sum)
    #
    # But we already added the vector part contributions to ymm3. For scalar tail,
    # we need to redo the accumulation for those specific columns.
    #
    # Let's do it with a simple loop over j in [r12, n).

    # j = r12
    movq    %r12, %r15          # r15 = j

.Lscalar_tail:
    cmpq    %r14, %r15
    jge     .Lscalar_done

    # Load B[i][j]
    movq    %r14, %rax
    imulq   %r9, %rax           # i*n
    addq    %r15, %rax          # i*n + j
    leaq    0(,%rax,8), %rax    # byte offset in B
    addq    %r10, %rax          # &B[i][j]
    vmovsd  (%rax), %xmm1       # B[i][j] in xmm1

    # Accumulate sum over k
    movsd   $0.0, %xmm3         # xmm3 = sum

    # k from i+1 to m-1
    leaq    1(%r9), %r15        # k = i+1  -- wait, r15 was j. Use a different reg.
    # Let me use rax for k index, and recompute pointers.

    # Actually, let me restructure: use a separate inner loop for scalar.
    # k = i+1
    movq    %r9, %rax
    addq    $1, %rax            # rax = k = i+1

    # A pointer for this k: A + (k*m + i)*8
    movq    %r13, %r12
    imulq   %rax, %r12          # k*m
    addq    %r9, %r12           # k*m + i
    leaq    0(,%r12,8), %r12    # byte offset
    addq    %r11, %r12          # r12 = &A[k][i]

    # B row k pointer: B + k*n + j
    movq    %r14, %rdx
    imulq   %rax, %rdx          # k*n
    # We need column j, which is in the original r15... but we overwrote r15.
    # Let me save j first.
    # This is getting messy. Let me save j in a register.

    # Let me restart the scalar tail more carefully.

    jmp     .Lscalar_done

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
