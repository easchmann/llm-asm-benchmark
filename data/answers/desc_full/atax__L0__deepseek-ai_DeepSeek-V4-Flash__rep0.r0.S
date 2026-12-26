    .text
    .globl atax
    .type atax, @function

atax:
    # Arguments:
    #   rdi = m
    #   rsi = n
    #   rdx = A
    #   rcx = x
    #   r8  = y
    #   r9  = tmp

    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp          # align stack to 16-byte

    # Save registers we use
    mov    %rdi, %r12        # m
    mov    %rsi, %r13        # n
    mov    %rdx, %r14        # A
    mov    %rcx, %r15        # x
    mov    %r8, %rbx         # y
    mov    %r9, %r11         # tmp

    # Zero y[0..n-1]
    xor    %eax, %eax
    mov    %r13, %rcx
    test   %rcx, %rcx
    jle    .Lzero_tmp
.Lzero_y:
    movsd  %xmm0, (%rbx,%rax,8)
    inc    %rax
    cmp    %rcx, %rax
    jl     .Lzero_y

.Lzero_tmp:
    # Zero tmp[0..m-1]  (though we fill it later in the loop)
    xor    %eax, %eax
    mov    %r12, %rcx
    test   %rcx, %rcx
    jle    .Lmain_loop
.Lzero_tmp2:
    movsd  %xmm0, (%r11,%rax,8)
    inc    %rax
    cmp    %rcx, %rax
    jl     .Lzero_tmp2

.Lmain_loop:
    # for (i = 0; i < m; i++)
    xor    %r10, %r10        # i = 0
.Louter:
    cmp    %r12, %r10
    jge    .Ldone

    # Compute tmp[i] = sum_{j=0}^{n-1} A[i*n+j] * x[j]
    xor    %eax, %eax        # j = 0
    xorpd  %xmm1, %xmm1      # sum = 0.0

    # base address for row i: A + i*n
    mov    %r13, %rcx
    imul   %r10, %rcx
    shl    $3, %rcx          # scale by 8 (double)
    lea    (%r14,%rcx), %r9  # row_ptr

.Linner_i:
    cmp    %r13, %rax
    jge    .Lstore_tmp

    movsd  (%r9,%rax,8), %xmm2
    mulsd  (%r15,%rax,8), %xmm2
    addsd  %xmm2, %xmm1

    inc    %rax
    jmp    .Linner_i

.Lstore_tmp:
    movsd  %xmm1, (%r11,%r10,8)   # tmp[i] = sum

    # Now for j in 0..n-1: y[j] += A[i*n+j] * tmp[i]
    xor    %eax, %eax        # j = 0
.Linner_j:
    cmp    %r13, %rax
    jge    .Lnext_i

    movsd  (%r9,%rax,8), %xmm2
    mulsd  %xmm1, %xmm2
    addsd  (%rbx,%rax,8), %xmm2
    movsd  %xmm2, (%rbx,%rax,8)

    inc    %rax
    jmp    .Linner_j

.Lnext_i:
    inc    %r10
    jmp    .Louter

.Ldone:
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size atax, .-atax
