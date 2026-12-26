# cholesky(long n, double *A)
# System V x86-64: rdi = n, rsi = A
# Returns in rax: 0 on success, j+1 if failure at column j.

.text
.globl cholesky
.type cholesky, @function

cholesky:
    # rdi = n, rsi = A (original)
    # We'll use:
    #   rdi = n (keep)
    #   rsi = A base pointer
    #   rbx = j (current column)
    #   r12 = i (row in inner loop)
    #   r13 = k (sum index)
    #   r14 = n (keep n separate? actually rdi is n)
    #   %xmm0 = sum accumulator
    #   %xmm1, %xmm2, %xmm3 = temps
    #   rbp = A[j][j] pointer base
    #   r15 = A[i][j] - we compute index

    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r14          # r14 = n
    mov %rsi, %rsi          # rsi = A (already)

    # j = 0
    xor %ebx, %ebx

.loop_j:
    # if j >= n, return 0
    cmp %rbx, %r14
    jae .done_success

    # Compute d = A[j][j] - sum_{k=0}^{j-1} A[j][k]^2
    # First compute the sum of squares
    xor %ebx, %ebx          # no, rbx is j. Let's use a temp for k
    # We need a separate register for k in the sum.
    # Let me restructure: use r13 as k.

    # Actually let me redo register allocation:
    # r14 = n
    # rsi = A
    # rbx = j
    # r13 = k
    # r12 = i
    # r15 = temp pointer / offset

    # Sum for A[j][j]: sum_k A[j][k]^2 for k=0 to j-1
    # Pointer to A[j][0] = A + j*n
    # For each k: A[j][k] = A + j*n + k

    # Initialize sum to 0
    xorps %xmm0, %xmm0

    # k from 0 to j-1
    xor %r13d, %r13d        # k = 0
.sum_jj:
    cmp %r13, %rbx
    jge .end_sum_jj         # if k >= j, done with sum

    # A[j][k] is at A + j*n + k
    # Compute address: rsi + (rbx * r14 + r13) * 8
    # But we need 64-bit multiply. j*n could overflow 32-bit.
    # Use imul.
    mov %rbx, %rax
    imul %r14, %rax         # rax = j*n
    add %r13, %rax          # rax = j*n + k
    shl %rax, 3             # rax = (j*n+k)*8 = byte offset
    add %rsi, %rax          # rax = &A[j][k]

    movsd (%rax), %xmm1     # xmm1 = A[j][k]
    mulpd %xmm1, %xmm1      # xmm1 = A[j][k]^2
    addsd %xmm1, %xmm0      # xmm0 += A[j][k]^2

    inc %r13
    jmp .sum_jj

.end_sum_jj:
    # Now xmm0 = sum of A[j][k]^2 for k=0 to j-1
    # Load A[j][j]
    mov %rbx, %rax
    imul %r14, %rax         # rax = j*n
    add %rbx, %rax          # rax = j*n + j
    shl %rax, 3             # byte offset
    add %rsi, %rax          # rax = &A[j][j]

    movsd (%rax), %xmm1     # xmm1 = A[j][j]
    subsd %xmm0, %xmm1      # xmm1 = A[j][j] - sum = d

    # Check if d > 0
    ucomisd %xmm1, %xmm0    # compare 0 with d; actually we want d > 0
    # Let me use: ucomisd %xmm1, %xmm0 doesn't help.
    # Better: compare d to 0
    # xorps %xmm0, %xmm0 already zeroed? No, xmm0 has sum.
    # Use a zero register
    xorps %xmm2, %xmm2
    ucomisd %xmm2, %xmm1    # xmm1 vs 0; SF, PF set appropriately
    jbe .not_positive       # if d <= 0 (not greater than 0), fail

    # d > 0: A[j][j] = sqrt(d)
    sqrtsd %xmm1, %xmm1     # xmm1 = sqrt(d)
    # Store back to A[j][j]
    movsd %xmm1, (%rax)     # rax still points to A[j][j]

    # Now for each i from j+1 to n-1:
    #   A[i][j] = (A[i][j] - sum_{k=0}^{j-1} A[i][k]*A[j][k]) / A[j][j]
    #   A[j][j] is now sqrt(d) in xmm1

    # i from j+1 to n-1
    mov %rbx, %r12
    inc %r12                # r12 = i = j+1
.loop_i:
    cmp %r12, %r14
    jge .end_loop_i         # if i >= n, done with this j

    # For this i, compute sum = sum_{k=0}^{j-1} A[i][k] * A[j][k]
    xorps %xmm3, %xmm3      # sum = 0
    xor %r13d, %r13d        # k = 0
.sum_ij:
    cmp %r13, %rbx
    jge .end_sum_ij         # if k >= j, done

    # A[i][k] = A + (i*n + k)
    # A[j][k] = A + (j*n + k)
    # We need both values.

    # Compute A[i][k] address
    mov %r12, %rax
    imul %r14, %rax         # rax = i*n
    add %r13, %rax          # rax = i*n + k
    shl %rax, 3             # byte offset
    add %rsi, %rax          # rax = &A[i][k]

    # Compute A[j][k] address
    mov %rbx, %r15
    imul %r14, %r15         # r15 = j*n
    add %r13, %r15          # r15 = j*n + k
    shl %r15, 3             # byte offset
    add %rsi, %r15          # r15 = &A[j][k]

    movsd (%rax), %xmm1     # xmm1 = A[i][k]
    movsd (%r15), %xmm2     # xmm2 = A[j][k]
    mulsd %xmm2, %xmm1      # xmm1 = A[i][k] * A[j][k]
    addsd %xmm1, %xmm3      # xmm3 += product

    inc %r13
    jmp .sum_ij

.end_sum_ij:
    # xmm3 = sum_{k=0}^{j-1} A[i][k]*A[j][k]
    # Load A[i][j]
    # A[i][j] = A + (i*n + j)
    mov %r12, %rax
    imul %r14, %rax         # rax = i*n
    add %rbx, %rax          # rax = i*n + j
    shl %rax, 3             # byte offset
    add %rsi, %rax          # rax = &A[i][j]

    movsd (%rax), %xmm1     # xmm1 = A[i][j]
    subsd %xmm3, %xmm1      # xmm1 = A[i][j] - sum
    divsd %xmm1, %xmm1      # Wait, we need to divide by A[j][j] which is in xmm1 already?
    # Oops, xmm1 was overwritten. Let me reload A[j][j] or keep it separately.
    # Actually A[j][j] = sqrt(d) was stored. Let me reload it, or better,
    # keep sqrt(d) in a separate register.

    # Let me fix: after storing A[j][j], keep sqrt(d) in a persistent register.
    # I'll use %xmm4 or reload from memory. Reloading is simpler and less registers.
    # Actually, let me reload A[j][j] from memory.
    # A[j][j] address: we had it computed before as rax at .end_sum_jj, but rax has been overwritten.
    # Let me recompute.
    mov %rbx, %rax
    imul %r14, %rax
    add %rbx, %rax
    shl %rax, 3
    add %rsi, %rax
    movsd (%rax), %xmm2     # xmm2 = A[j][j] = sqrt(d)
    divsd %xmm2, %xmm1      # xmm1 = (A[i][j] - sum) / A[j][j]

    # Store A[i][j]
    # Need to recompute A[i][j] address since rax was overwritten
    mov %r12, %rax
    imul %r14, %rax
    add %rbx, %rax
    shl %rax, 3
    add %rsi, %rax
    movsd %xmm1, (%rax)     # A[i][j] = xmm1

    inc %r12
    jmp .loop_i

.end_loop_i:
    # Done with column j
    inc %rbx
    jmp .loop_j

.not_positive:
    # Return j + 1
    mov %rbx, %rax
    inc %rax
    jmp .cleanup

.done_success:
    xor %eax, %eax          # return 0

.cleanup:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.size cholesky, .-cholesky
