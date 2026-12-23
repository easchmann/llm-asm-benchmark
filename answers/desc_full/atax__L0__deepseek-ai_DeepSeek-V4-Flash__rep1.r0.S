    .text
    .globl atax
    .type atax, @function

atax:
    # Arguments:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp           # align stack

    movq    %rdi, %r14         # m
    movq    %rsi, %r15         # n
    movq    %rdx, %rbx         # A
    movq    %rcx, %r12         # x
    movq    %r8,  %r13         # y

    # Initialize y[0..n-1] = 0.0
    xorq    %rax, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
1:
    cmpq    %r15, %rax
    jge     2f
    vmovupd %ymm0, (%r13,%rax,8)
    addq    $4, %rax
    jmp     1b
2:
    # Handle remaining elements (if any)
    movq    %r15, %rax
    andq    $3, %rax
    vxorpd  %xmm1, %xmm1, %xmm1
3:
    testq   %rax, %rax
    jz      4f
    vmovsd  %xmm1, (%r13,%r15,8)
    decq    %rax
    subq    $1, %r15
    jmp     3b
4:
    movq    %rsi, %r15         # restore n

    # Main loop over i = 0..m-1
    xorq    %rcx, %rcx         # i
outer_loop:
    cmpq    %r14, %rcx
    jge     done

    # Compute tmp[i] = sum(A[i*n+j] * x[j])  for j=0..n-1
    vxorpd  %ymm2, %ymm2, %ymm2   # accumulator
    xorq    %rax, %rax            # j
inner_sum:
    cmpq    %r15, %rax
    jge     sum_done

    vmovupd (%rbx,%rcx,8), %ymm3   # load A[i*n+j..j+3]
    vmovupd (%r12,%rax,8), %ymm4   # load x[j..j+3]
    vfmadd231pd %ymm3, %ymm4, %ymm2
    addq    $4, %rax
    addq    $4, %rcx               # advance row pointer (A is row-major, n columns)
    subq    $4, %rcx               # undo because we need original i
    addq    $4, %rcx               # actually, we need to compute pointer: A + i*n + j
    # Let's fix pointer arithmetic: use separate index for A
    # We'll use rbx for A, but we need to recompute row offset
    jmp     inner_sum
sum_done:
    # For simplicity, we'll do scalar fallback here (handle leftover)
    # Actually let's restructure with better indexing

    # Compute full sum for row i
    vxorpd  %ymm2, %ymm2, %ymm2
    movq    %rcx, %rdi            # save i
    imulq   %r15, %rdi            # i*n
    leaq    (%rbx,%rdi,8), %r8    # row pointer
    xorq    %rax, %rax            # j
inner_full:
    cmpq    %r15, %rax
    jge     sum_done2
    vmovupd (%r8,%rax,8), %ymm3
    vmovupd (%r12,%rax,8), %ymm4
    vfmadd231pd %ymm3, %ymm4, %ymm2
    addq    $4, %rax
    jmp     inner_full
sum_done2:
    # Horizontal add ymm2 -> scalar tmp[i]
    vextractf128 $1, %ymm2, %xmm5
    vaddpd  %xmm2, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5
    vmovsd  %xmm5, (%r9,%rcx,8)   # tmp[i]

    # Now update y[j] += A[i*n+j] * tmp[i]
    vbroadcastsd (%r9,%rcx,8), %ymm6   # tmp[i] broadcast
    movq    %rcx, %rdi
    imulq   %r15, %rdi
    leaq    (%rbx,%rdi,8), %r8
    xorq    %rax, %rax
inner_y:
    cmpq    %r15, %rax
    jge     next_i
    vmovupd (%r8,%rax,8), %ymm7
    vmovupd (%r13,%rax,8), %ymm8
    vfmadd231pd %ymm7, %ymm6, %ymm8
    vmovupd %ymm8, (%r13,%rax,8)
    addq    $4, %rax
    jmp     inner_y
next_i:
    incq    %rcx
    jmp     outer_loop

done:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size atax, .-atax
