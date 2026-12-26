    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V x86-64 calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi2d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save arguments to callee-saved registers
    mov     %rdi, %r12      # r12 = tsteps
    mov     %rsi, %r13      # r13 = n
    mov     %rdx, %r14      # r14 = A
    mov     %rcx, %r15      # r15 = B

    # Load the constant 0.2 into an XMM register
    movsd   $0.2, %xmm0
    movsd   %xmm0, %xmm1    # Keep a copy in xmm1

.tsteps_loop:
    # Step 1: B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    # for i in 1..n-2, j in 1..n-2

    mov     %r13, %rbx
    dec     %rbx            # rbx = n-2, the last interior index (i_max)

    # i loop for first step
    mov     $1, %rbx        # Wait, rbx was overwritten. Let me restructure.
    # Actually, I need to be more careful with register usage.

    # Let me restart the inner loops with clearer register assignments.
    # Use rax for i, rcx for j in the inner loop, but rcx is B. Let me use r8, r9, r10, r11.

    # Actually, let me use:
    # r12 = tsteps (outer loop counter)
    # r13 = n
    # r14 = A
    # r15 = B
    # rax = i (row index for current step)
    # rcx = j (column index for current step)
    # But we need to preserve the base pointers. Let's use:
    # r8 = A + i*n (pointer to A[i][0])
    # r9 = B + i*n (pointer to B[i][0])
    # r10 = A + (i-1)*n
    # r11 = A + (i+1)*n

    # First step: compute B from A
    # i from 1 to n-2
    mov     $1, %rax        # i = 1
    cmp     %r13, %rax      # if i >= n-1, skip
    # Actually, we loop while i < n-1, i.e., i <= n-2
    # n-2 = r13 - 2
    lea     -2(%r13), %rcx  # rcx = n-2 (max i for interior)
    # Wait, we need two counters or just compare. Let's do:
    # for i = 1; i < n-1; i++

    # Let me restructure with a cleaner approach using explicit loops.

    # First half of each step: A -> B
    # Second half of each step: B -> A

    # We'll use:
    # rax = i (current row)
    # rcx = j (current column) -- but we need to save/restore carefully
    # Let's use r8 for i and r9 for j in the inner loops to avoid clobbering.

    # Actually, the System V ABI says r8-r11 are caller-saved, so we can use them freely.
    # But we already pushed rbx, r12-r15. Let's use r8, r9, r10, r11 for loop variables.

    # Let me redo this more carefully.

    # r12 = tsteps
    # r13 = n
    # r14 = A base
    # r15 = B base

    # Outer loop over tsteps
    # We'll decrement r12 and loop until zero.

    # For each step:
    #   Phase 1: For i=1 to n-2, for j=1 to n-2:
    #       B[i*n+j] = 0.2*(A[i*n+j] + A[i*n+j-1] + A[i*n+j+1] + A[(i+1)*n+j] + A[(i-1)*n+j])
    #   Phase 2: For i=1 to n-2, for j=1 to n-2:
    #       A[i*n+j] = 0.2*(B[i*n+j] + B[i*n+j-1] + B[i*n+j+1] + B[(i+1)*n+j] + B[(i-1)*n+j])

    # Let me write the first step's phase 1.

    # i loop: i from 1 to n-2
    mov     $1, %r8         # r8 = i = 1
    lea     -2(%r13), %r9   # r9 = n-2 (max interior index)

.phase1_outer:
    # r8 = i (current row, 1 <= i <= n-2)
    # Compute pointers for this row and adjacent rows
    # A[i][0] = r14 + i * n * 8
    # A[i-1][0] = r14 + (i-1) * n * 8
    # A[i+1][0] = r14 + (i+1) * n * 8
    # Similarly for B.

    # Let's compute:
    # r10 = A + i*n
    # r11 = A + (i-1)*n
    # We'll compute j loop in r9? No, r9 is used for n-2. Let's use r11 for j.

    # Actually, let me use:
    # r8 = i
    # r10 = A + i*n (base of row i in A)
    # r11 = A + (i-1)*n (base of row i-1 in A)
    # r12 was tsteps... I need to be careful.

    # Let me re-save: I'll use r10, r11 for row pointers, and r9 for j.

    # Compute A + i*n*8:
    imul    %r13, %r8, %r10   # r10 = i * n
    imul    $8, %r10, %r10     # r10 = i * n * 8
    add     %r14, %r10         # r10 = A + i*n*8

    # Compute A + (i-1)*n*8:
    dec     %rax                # Wait, rax isn't i. r8 is i.
    # Let me just compute (i-1)*n:
    lea     -1(%r8), %rax       # rax = i-1
    imul    %r13, %rax, %rax    # rax = (i-1)*n
    imul    $8, %rax, %rax      # rax = (i-1)*n*8
    add     %r14, %rax          # rax = A + (i-1)*n*8

    # Now j loop: j from 1 to n-2
    mov     $1, %rcx            # rcx = j = 1

.phase1_inner:
    # rcx = j (1 <= j <= n-2)
    # A[i][j] = *(r10 + j*8)
    # A[i][j-1] = *(r10 + (j-1)*8)
    # A[i][j+1] = *(r10 + (j+1)*8)
    # A[i-1][j] = *(rax + j*8)
    # A[i+1][j] = *(r10 + n*8 + j*8)  -- wait, A[i+1][j] = A + (i+1)*n*8 + j*8

    # Let me compute A[i+1][0] too:
    # (i+1)*n*8
    lea     1(%r8), %rbx        # rbx = i+1
    imul    %r13, %rbx, %rbx    # rbx = (i+1)*n
    imul    $8, %rbx, %rbx      # rbx = (i+1)*n*8
    add     %r14, %rbx          # rbx = A + (i+1)*n*8

    # Now compute the five values
    # j*8
    imul    $8, %rcx, %r11      # r11 = j*8

    # A[i][j] = *(r10 + r11)
    movsd   (%r10, %r11), %xmm2

    # A[i][j-1] = *(r10 + r11 - 8)
    movsd   -8(%r10, %r11), %xmm3

    # A[i][j+1] = *(r10 + r11 + 8)
    movsd   8(%r10, %r11), %xmm4

    # A[i-1][j] = *(rax + r11)
    movsd   (%rax, %r11), %xmm5

    # A[i+1][j] = *(rbx + r11)
    movsd   (%rbx, %r11), %xmm6

    # Sum: xmm2 + xmm3 + xmm4 + xmm5 + xmm6
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2

    # Multiply by 0.2
    mulsd   %xmm0, %xmm2

    # Store to B[i][j] = *(B + i*n*8 + j*8)
    # B + i*n*8 = r15 + r10 (since r10 = i*n*8 and r14 was A, but we need B + i*n*8)
    # Actually, r10 = A + i*n*8. We need B + i*n*8.
    # Let me compute B + i*n*8 separately or just use r15 + i*n*8.
    # i*n*8 is in... we had r10 = i*n*8 (the offset). Let me recompute or save it.
    # Actually, r10 = i*n*8 + r14. The offset i*n*8 = r10 - r14. But that's awkward.
    # Let me just recompute: B + i*n*8 + j*8
    # We have r10 - r14 = i*n*8. Or just compute:
    imul    %r13, %r8, %r10     # r10 = i*n (reuse)
    imul    $8, %r10, %r10      # r10 = i*n*8
    add     %r15, %r10          # r10 = B + i*n*8
    add     %r11, %r10          # r10 = B + i*n*8 + j*8

    movsd   %xmm2, (%r10)

    # Next j
    inc     %rcx
    cmp     %r9, %rcx           # compare j with n-2
    jle     .phase1_inner

    # Next i
    inc     %r8
    cmp     %r9, %r8            # compare i with n-2
    jle     .phase1_outer

    # Phase 2: A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    mov     $1, %r8             # r8 = i = 1

.phase2_outer:
    # r8 = i (1 <= i <= n-2)
    # Compute B + i*n*8, B + (i-1)*n*8, B + (i+1)*n*8
    imul    %r13, %r8, %r10     # r10 = i*n
    imul    $8, %r10, %r10      # r10 = i*n*8
    add     %r15, %r10          # r10 = B + i*n*8

    lea     -1(%r8), %rax       # rax = i-1
    imul    %r13, %rax, %rax    # rax = (i-1)*n
    imul    $8, %rax, %rax      # rax = (i-1)*n*8
    add     %r15, %rax          # rax = B + (i-1)*n*8

    lea     1(%r8), %rbx        # rbx = i+1
    imul    %r13, %rbx, %rbx    # rbx = (i+1)*n
    imul    $8, %rbx, %rbx      # rbx = (i+1)*n*8
    add     %r15, %rbx          # rbx = B + (i+1)*n*8

    # j loop
    mov     $1, %rcx            # rcx = j = 1

.phase2_inner:
    # rcx = j (1 <= j <= n-2)
    imul    $8, %rcx, %r11      # r11 = j*8

    # B[i][j] = *(r10 + r11)
    movsd   (%r10, %r11), %xmm2

    # B[i][j-1] = *(r10 + r11 - 8)
    movsd   -8(%r10, %r11), %xmm3

    # B[i][j+1] = *(r10 + r11 + 8)
    movsd   8(%r10, %r11), %xmm4

    # B[i-1][j] = *(rax + r11)
    movsd   (%rax, %r11), %xmm5

    # B[i+1][j] = *(rbx + r11)
    movsd   (%rbx, %r11), %xmm6

    # Sum
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2

    # Multiply by 0.2
    mulsd   %xmm0, %xmm2

    # Store to A[i][j] = *(A + i*n*8 + j*8)
    # Recompute A + i*n*8:
    imul    %r13, %r8, %r10     # r10 = i*n
    imul    $8, %r10, %r10      # r10 = i*n*8
    add     %r14, %r10          # r10 = A + i*n*8
    add     %r11, %r10          # r10 = A + i*n*8 + j*8

    movsd   %xmm2, (%r10)

    # Next j
    inc     %rcx
    cmp     %r9, %rcx
    jle     .phase2_inner

    # Next i
    inc     %r8
    cmp     %r9, %r8
    jle     .phase2_outer

    # Decrement tsteps
    dec     %r12
    jne     .tsteps_loop

    # Done
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size jacobi2d, .-jacobi2d
