    .text
    .globl gemver
    .p2align 4

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10

    # Save alpha and beta to stack (they are in xmm0 and xmm1)
    movsd   %xmm0, -8(%rsp)
    movsd   %xmm1, -16(%rsp)

    # Load parameters
    # rdi = n
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # r10 = w
    # r11 = x
    # r12 = y
    # r13 = z
    # xmm0 = alpha
    # xmm1 = beta

    # Save pointers
    movq    %rdi, %r14      # n -> r14
    movq    %rsi, %r15      # A -> r15
    movq    %rdx, %r13      # u1 -> r13
    movq    %rcx, %rbx      # v1 -> rbx
    movq    %r8,  %r12      # u2 -> r12

    testq   %r14, %r14
    jne     .Lstart

.Ldone:
    addq    $56, %rsp
    popq    %rbp
    ret

.Lstart:
    # Step 1: A = A + u1*v1^T + u2*v2^T
    # For each i (row of u1/u2):
    #   For each j (col of v1/v2):
    #     A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]

    xorl    %edi, %edi      # i = 0
.Lstep1_outer:
    # Load u1[i] and u2[i]
    movsd   (%r13,%rdi,8), %xmm4
    movsd   (%r12,%rdi,8), %xmm5

    # Compute base address for row i of A
    movq    %rdi, %rax
    imulq   %r14, %rax
    leaq    (%r15,%rax,8), %rax  # rax = &A[i*n]

    xorl    %ecx, %ecx      # j = 0
.Lstep1_inner:
    # Load v1[j] and v2[j]
    movsd   (%rbx,%rcx,8), %xmm6
    movsd   56(%rbp), %xmm7    # placeholder, will fix
    # Actually, r9 is v2. Let's reload properly.
    # r9 was passed in r9, but we saved other things.
    # Let's reload v2 pointer. It was in r9 originally.
    # We didn't save r9. Let's fix the prologue.

    # Let me re-examine the calling convention:
    # 1: rdi = n
    # 2: rsi = A
    # 3: rdx = u1
    # 4: rcx = v1
    # 5: r8  = u2
    # 6: r9  = v2
    # 7: r10 = w
    # 8: r11 = x
    # 9: r12 = y
    # 10: r13 = z
    # xmm0 = alpha
    # xmm1 = beta

    # I saved:
    # r14 = n
    # r15 = A
    # r13 = u1
    # rbx = v1
    # r12 = u2
    # I didn't save v2, w, x, y, z!

    # Let me rewrite this more carefully.

    .size gemver, .-gemver
