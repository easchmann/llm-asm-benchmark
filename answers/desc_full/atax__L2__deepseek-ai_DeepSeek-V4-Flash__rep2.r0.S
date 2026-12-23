.text
.globl atax
.type atax, @function

atax:
    # Arguments:
    #   rdi = m
    #   rsi = n
    #   rdx = A (m x n, row-major)
    #   rcx = x (n elements)
    #   r8  = y (n elements, output)
    #   r9  = tmp (m elements, scratch)

    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp              # align stack to 16 bytes

    # Save parameters
    mov    %rdi, %r12            # m
    mov    %rsi, %r13            # n
    mov    %rdx, %r14            # A
    mov    %rcx, %r15            # x
    mov    %r9, %rbx             # tmp

    # Compute tmp = A * x  (size m)
    xor    %eax, %eax            # i = 0
.Lloop_row:
    cmp    %r12, %rax
    jge    .Lrow_done

    # For each row i, compute dot product of row i with x
    xor    %ecx, %ecx            # sum in SSE register
    pxor   %xmm0, %xmm0          # float64 accumulator

    # Row pointer = A + i*n
    mov    %r14, %rdx
    imul   %rax, %r13, %rsi      # offset = i * n
    add    %rsi, %rdx            # rdx = &A[i][0]

    xor    %edi, %edi            # j = 0
.Ldot_col:
    cmp    %r13, %rdi
    jge    .Ldot_done

    # Load A[i][j] and x[j], multiply, accumulate
    movsd  (%rdx,%rdi,8), %xmm1  # A[i][j]
    movsd  (%r15,%rdi,8), %xmm2  # x[j]
    mulsd  %xmm2, %xmm1
    addsd  %xmm1, %xmm0

    inc    %rdi
    jmp    .Ldot_col
.Ldot_done:
    # Store tmp[i] = result
    movsd  %xmm0, (%rbx,%rax,8)

    inc    %rax
    jmp    .Lloop_row
.Lrow_done:

    # Now compute y = AT * tmp  => y[j] = sum_{i} A[i][j] * tmp[i]
    # Since AT = A^T, the column sum over A[i][j]*tmp[i]
    # We'll initialize y to 0, then iterate rows and accumulate to y columns.

    # Zero out y vector (n elements)
    xor    %eax, %eax
.Lzero_y:
    cmp    %r13, %rax
    jge    .Lzero_done
    movq   $0, (%r8,%rax,8)
    inc    %rax
    jmp    .Lzero_y
.Lzero_done:

    # For each row i, for each column j: y[j] += A[i][j] * tmp[i]
    xor    %eax, %eax            # i = 0
.Lrow2:
    cmp    %r12, %rax
    jge    .Ldone

    # Load tmp[i]
    movsd  (%rbx,%rax,8), %xmm3  # tmp[i]

    # Row pointer
    mov    %r14, %rdx
    imul   %rax, %r13, %rsi      # offset = i*n
    add    %rsi, %rdx

    # Column loop
    xor    %edi, %edi            # j = 0
.Lcol2:
    cmp    %r13, %rdi
    jge    .Lcol2_done

    # Load A[i][j]
    movsd  (%rdx,%rdi,8), %xmm4
    mulsd  %xmm3, %xmm4          # A[i][j] * tmp[i]

    # Add to y[j]
    movsd  (%r8,%rdi,8), %xmm5
    addsd  %xmm4, %xmm5
    movsd  %xmm5, (%r8,%rdi,8)

    inc    %rdi
    jmp    .Lcol2
.Lcol2_done:

    inc    %rax
    jmp    .Lrow2
.Ldone:

    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

.size atax, .-atax
