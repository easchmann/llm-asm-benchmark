    .section .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    # Arguments:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = A
    # %rcx = B
    #
    # We need to preserve: rbp, rbx, r12, r13, r14, r15, rdi, rsi, rdx, rcx? 
    # Actually System V: caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # Callee-saved: rbp, rbx, r12-r15
    #
    # Let's save the values we need:
    # tsteps, n, A, B
    #
    # We'll use:
    # r12 = tsteps (or keep in a register)
    # r13 = n
    # r14 = A
    # r15 = B
    #
    # Actually, let me think about this more carefully.

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12    # tsteps
    movq    %rsi, %r13    # n
    movq    %rdx, %r14    # A
    movq    %rcx, %r15    # B

    # Set up loop counter for tsteps
    movq    $0, %rbx      # t = 0

.tloop_start:
    cmpq    %rbx, %r12
    jge     .done

    # --- First pass: compute B from A ---
    # B[i*n+j] = 0.2 * (A[i*n+j] + A[i*n+j-1] + A[i*n+j+1] + A[(i+1)*n+j] + A[(i-1)*n+j])
    # for i = 1 to n-2, j = 1 to n-2

    # Load 0.2 into xmm0
    movsd   .L0_2, %xmm0

    # Set i = 1
    movq    $1, %r11      # i (caller-saved, fine to use)

.i_loop_1:
    cmpq    %r13, %r11
    # i < n-1, so i < n-1 means i+1 < n, i.e., i <= n-2
    # We want i from 1 to n-2 inclusive
    # So continue while i < n-1
    leaq    -1(%r13), %r10   # n-1
    cmpq    %r10, %r11
    jge     .j_loop_end_1     # if i >= n-1, exit i loop

    # j = 1
    movq    $1, %r9       # j

.j_loop_1:
    # Continue while j < n-1
    cmpq    %r10, %r9
    jge     .i_loop_end_1

    # Compute index = i*n + j
    # A_index = i*n + j
    # We need:
    # A[i*n+j], A[i*n+j-1], A[i*n+j+1], A[(i+1)*n+j], A[(i-1)*n+j]
    #
    # Let idx = i * n + j
    # Then:
    # A[idx]     = A[i*n + j]
    # A[idx - 1] = A[i*n + j - 1]
    # A[idx + 1] = A[i*n + j + 1]
    # A[idx + n] = A[(i+1)*n + j]
    # A[idx - n] = A[(i-1)*n + j]
    #
    # B[idx] = 0.2 * (sum)

    # Compute idx = i * n + j
    imulq   %r13, %r11    # r11 = i * n
    addq    %r9, %r11     # r11 = i*n + j = idx
    # But we used r11 for i, so let's use a temp
    # Actually, let me redo this. Let's use %rax for the index computation
    # But wait, we already used r11 for i. Let me be more careful.

    # Let me restart the inner loop logic more carefully.
    # i is in %r11, j is in %r9
    # idx = i * n + j

    # We need to compute i * n + j
    # Use %rax (caller-saved)
    movq    %r11, %rax
    imulq   %r13, %rax    # rax = i * n
    addq    %r9, %rax     # rax = i*n + j = idx

    # Now load the 5 values
    # A[idx]
    movsd   (%r14, %rax, 1), %xmm1
    # A[idx - 1]
    movsd   -8(%r14, %rax, 1), %xmm2
    # A[idx + 1]
    movsd   8(%r14, %rax, 1), %xmm3
    # A[idx + n]
    leaq    (%rax, %r13), %r8
    movsd   (%r14, %r8, 1), %xmm4
    # A[idx - n]
    leaq    -(%r13)(%rax), %r8
    movsd   (%r14, %r8, 1), %xmm5

    # Sum: xmm1 + xmm2 + xmm3 + xmm4 + xmm5
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1

    # Multiply by 0.2
    mulsd   %xmm0, %xmm1

    # Store to B[idx]
    movsd   %xmm1, (%r15, %rax, 1)

    # j++
    incq    %r9
    jmp     .j_loop_1

.i_loop_end_1:
    # i++
    incq    %r11
    jmp     .i_loop_1

.j_loop_end_1:
    # --- Second pass: compute A from B ---
    # A[i*n+j] = 0.2 * (B[i*n+j] + B[i*n+j-1] + B[i*n+j+1] + B[(i+1)*n+j] + B[(i-1)*n+j])

    # i = 1
    movq    $1, %r11      # i

.i_loop_2:
    leaq    -1(%r13), %r10   # n-1
    cmpq    %r10, %r11
    jge     .j_loop_end_2

    # j = 1
    movq    $1, %r9       # j

.j_loop_2:
    cmpq    %r10, %r9
    jge     .i_loop_end_2

    # idx = i * n + j
    movq    %r11, %rax
    imulq   %r13, %rax
    addq    %r9, %rax     # rax = idx

    # Load 5 values from B
    movsd   (%r15, %rax, 1), %xmm1
    movsd   -8(%r15, %rax, 1), %xmm2
    movsd   8(%r15, %rax, 1), %xmm3
    leaq    (%rax, %r13), %r8
    movsd   (%r15, %r8, 1), %xmm4
    leaq    -(%r13)(%rax), %r8
    movsd   (%r15, %r8, 1), %xmm5

    # Sum
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1

    # Multiply by 0.2
    mulsd   %xmm0, %xmm1

    # Store to A[idx]
    movsd   %xmm1, (%r14, %rax, 1)

    # j++
    incq    %r9
    jmp     .j_loop_2

.i_loop_end_2:
    incq    %r11
    jmp     .i_loop_2

.j_loop_end_2:
    # t++
    incq    %rbx
    jmp     .tloop_start

.done:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.L0_2:
    .quad   0x3FC999999999999A   # 0.2

    .size jacobi2d, .-jacobi2d
