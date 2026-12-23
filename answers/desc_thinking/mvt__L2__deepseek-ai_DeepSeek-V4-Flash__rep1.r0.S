.text
.globl mvt
.type mvt, @function

mvt:
    # Save callee-saved registers (System V)
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    subq $8, %rsp          # align stack (16-byte)

    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    mov %rdi, %r10          # r10 = n
    mov %rsi, %r11          # r11 = x1 pointer
    mov %rdx, %r12          # r12 = x2 pointer
    mov %rcx, %r13          # r13 = y_1 pointer
    mov %r8,  %r14          # r14 = y_2 pointer
    mov %r9,  %r15          # r15 = A pointer

    # Handle n==0 (but spec says n>=1, so skip check)
    # We'll use r10 = n, and maintain counters.

    # We'll loop over i = 0..n-1 for each output vector.
    # For x1: for each i, x1[i] += sum_j A[i*n+j]*y_1[j]
    # For x2: for each i, x2[i] += sum_j A[j*n+i]*y_2[j]

    # Strategy: use vector dot product with unrolling but handle arbitrary n.
    # For simplicity, we'll use scalar loops with SSE2 for double operations
    # and process one row at a time.

    # Since we need both A and A^T, we'll just loop i and j in scalar fashion.

    # Process x1 and x2 separately.

    # First, compute x1: x1[i] = x1[i] + sum_{j=0}^{n-1} A[i*n+j]*y_1[j]
    # We'll loop i from 0 to n-1, inner loop j from 0 to n-1.

    # Use xmm0 for accumulation? We'll load x1[i] into xmm0, add sums, store back.
    # Also use xmm1 for y_1[j], xmm2 for A element.

    xor %r8, %r8            # r8 = i
.L1_loop_i:
    cmp %r10, %r8
    jge .L1_done
    # Compute x1[i]
    movsd (%r11,%r8,8), %xmm0   # xmm0 = x1[i]
    # Compute pointer to row i of A: A + i*n*8
    mov %r10, %rax
    imul %r8, %rax              # rax = i*n
    lea (%r15,%rax,8), %rbx     # rbx = &A[i*n]

    # Inner loop j
    xor %rcx, %rcx              # rcx = j
.L1_inner:
    cmp %r10, %rcx
    jge .L1_inner_done
    # Load y_1[j] and A[i*n+j]
    movsd (%r13,%rcx,8), %xmm1   # y_1[j]
    movsd (%rbx,%rcx,8), %xmm2   # A[i*n+j]
    mulsd %xmm1, %xmm2           # A*y_1
    addsd %xmm2, %xmm0           # sum
    inc %rcx
    jmp .L1_inner
.L1_inner_done:
    movsd %xmm0, (%r11,%r8,8)   # store x1[i]
    inc %r8
    jmp .L1_loop_i
.L1_done:

    # Now compute x2: x2[i] = x2[i] + sum_{j=0}^{n-1} A[j*n+i]*y_2[j]
    # So for each i, we need column i of A.
    xor %r8, %r8                # i
.L2_loop_i:
    cmp %r10, %r8
    jge .L2_done
    movsd (%r12,%r8,8), %xmm0   # x2[i]
    # Inner loop over j: j*n + i -> A[j*n + i]
    xor %rcx, %rcx              # j
.L2_inner:
    cmp %r10, %rcx
    jge .L2_inner_done
    # Compute index = j*n + i
    mov %r10, %rax
    imul %rcx, %rax              # rax = j*n
    add %r8, %rax                # rax = j*n + i
    lea (%r15,%rax,8), %rbx      # &A[j*n+i]
    movsd (%r14,%rcx,8), %xmm1   # y_2[j]
    movsd (%rbx), %xmm2          # A[j*n+i]
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    inc %rcx
    jmp .L2_inner
.L2_inner_done:
    movsd %xmm0, (%r12,%r8,8)   # store x2[i]
    inc %r8
    jmp .L2_loop_i
.L2_done:

    # Restore callee-saved registers
    addq $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size mvt, .-mvt
