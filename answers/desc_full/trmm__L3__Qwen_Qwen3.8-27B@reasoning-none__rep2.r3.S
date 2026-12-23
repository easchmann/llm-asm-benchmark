    .text
    .globl trmm
    .type trmm, @function

trmm:
    # System V ABI argument passing:
    # %rdi = m
    # %rsi = n
    # %xmm0 = alpha
    # %rdx = A (const double *)
    # %rcx = B (double *)
    
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Map arguments to working registers
    mov  %rdi, %r12      # r12 = m
    mov  %rsi, %r13      # r13 = n
    mov  %rdx, %r14      # r14 = A pointer
    mov  %rcx, %r15      # r15 = B pointer

    # Save alpha to a dedicated stack slot
    movsd %xmm0, -16(%rsp)   # Store alpha at [rsp-16] (after 6 pushes, each 8 bytes = 48 bytes, but let's be safe)
    # Actually, let's use a simpler approach: store in a register or just reload from memory
    # Since we can't use xmm0 as accumulator without saving, let's use stack
    # After 6 pushes, rsp has changed. Let's save alpha properly.
    # Let me redo the save with proper offsets.
    
    # Clear stack and redo
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp

    # Redo with cleaner approach
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save alpha: use a stack slot relative to rbp would be safer, but we didn't set rbp
    # Let's just keep alpha in a dedicated register. Since we need it throughout,
    # let's save it to the stack at a known offset. After 6 pushes, rsp is at original_rsp - 48.
    # alpha is in xmm0. Let's save it at [rsp-8] (7th slot)
    movsd %xmm0, -8(%rsp)

    # Now: r12=m, r13=n, r14=A, r15=B, alpha at [rsp-8]
    # Loop: i from 0 to m-1
    mov  $0, %rax            # rax = i

.Loop_i:
    cmp  %rax, %r12
    jge  .Done_i

    # For this i, compute B_new[i][j] = alpha * sum_{k=i}^{m-1} A[k][i] * B_old[k][j]
    # We must read B_old values before overwriting B_new values for row i.
    # Since we're computing row i of the result, and we read B[k][j] for k >= i,
    # when k = i, we read B[i][j] which is the old value (not yet overwritten for this i if we process carefully).
    # Actually, we overwrite B[i][j] after computing it. But we read B[k][j] for k from i to m-1.
    # When k=i, we read B[i][j] (old value), compute, then store to B[i][j].
    # For k>i, we read B[k][j] which hasn't been modified yet (since we're only modifying row i).
    # So the in-place update is safe as long as we read B[k][j] before writing B[i][j] for the same j.
    
    mov  $0, %rbx            # rbx = j

.Loop_j:
    cmp  %rbx, %r13
    jge  .Next_i

    # Initialize accumulator to 0.0
    xorpd %xmm0, %xmm0       # xmm0 = 0.0

    # Inner loop: k from i to m-1
    mov  %rax, %rcx          # rcx = k = i

.Loop_k:
    cmp  %rcx, %r12
    jge  .Finish_j

    # Load A[k][i]: index = k * m + i
    mov  %rcx, %r8
    imul %r12, %r8           # r8 = k * m
    add  %rax, %r8           # r8 = k * m + i
    lea  (%r14, %r8, 8), %r9 # r9 = &A[k][i]
    movsd (%r9), %xmm1       # xmm1 = A[k][i]

    # Load B[k][j]: index = k * n + j
    mov  %rcx, %r10
    imul %r13, %r10          # r10 = k * n
    add  %rbx, %r10          # r10 = k * n + j
    lea  (%r15, %r10, 8), %r11 # r11 = &B[k][j]
    movsd (%r11), %xmm2      # xmm2 = B[k][j]

    # Accumulate: acc += A[k][i] * B[k][j]
    mulsd %xmm1, %xmm2       # xmm2 = A[k][i] * B[k][j]
    addsd %xmm2, %xmm0       # xmm0 += xmm2

    add  $1, %rcx            # k++
    jmp  .Loop_k

.Finish_j:
    # Multiply by alpha
    movsd -8(%rsp), %xmm3    # xmm3 = alpha
    mulsd %xmm0, %xmm3       # xmm3 = alpha * acc

    # Store to B[i][j]: index = i * n + j
    mov  %rax, %r8
    imul %r13, %r8           # r8 = i * n
    add  %rbx, %r8           # r8 = i * n + j
    lea  (%r15, %r8, 8), %r9 # r9 = &B[i][j]
    movsd %xmm3, (%r9)       # B[i][j] = result

    add  $1, %rbx            # j++
    jmp  .Loop_j

.Next_i:
    add  $1, %rax            # i++
    jmp  .Loop_i

.Done_i:
    # Restore stack and registers
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
