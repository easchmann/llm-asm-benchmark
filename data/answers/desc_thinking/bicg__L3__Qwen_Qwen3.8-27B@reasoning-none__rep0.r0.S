    .text
    .globl bicg
    .type bicg, @function

bicg:
    # void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
    # System V ABI:
    #   rdi = m
    #   rsi = n
    #   rdx = A
    #   rcx = s
    #   r8  = q
    #   r9  = p
    #   [rsp+8] = r

    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12  # r12 = m
    movq %rsi, %r13  # r13 = n
    movq %rdx, %r14  # r14 = A
    movq %rcx, %r15  # r15 = s
    movq %r8, %rbx   # rbx = q

    # Load r pointer from stack
    movq (%rsp+8), %r11  # r11 = r

    # We need to compute:
    # s = A^T * r: s[j] = sum over i of A[i*m + j] * r[i], for j in 0..m-1
    # q = A * p: q[i] = sum over j of A[i*m + j] * p[j], for i in 0..n-1

    # Let's compute s first.
    # s[j] = sum_{i=0}^{n-1} A[i*m+j] * r[i]

    # And q[i] = sum_{j=0}^{m-1} A[i*m+j] * p[j]

    # We'll do s computation first.

    # For s[j], j = 0..m-1
    # Each s[j] is a dot product of column j of A with vector r.

    # Let's initialize s[0..m-1] to 0.
    # We can use vector operations for this.

    # Initialize s to zeros
    movq $0, %r10  # r10 = 0
    # We'll zero out s using movapd in chunks of 8 bytes (1 double) or use xorpd

    # Let's compute s first using a double loop
    # For j in 0..m-1:
    #   s[j] = 0
    #   For i in 0..n-1:
    #     s[j] += A[i*m + j] * r[i]

    # Then compute q
    # For i in 0..n-1:
    #   q[i] = 0
    #   For j in 0..m-1:
    #     q[i] += A[i*m + j] * p[j]

    # Let's do this with scalar loops for clarity, but we can optimize with vectors.

    # Actually, let's use a more vectorized approach.

    # For computing s = A^T * r:
    # s[j] = sum_i A[i][j] * r[i]

    # For computing q = A * p:
    # q[i] = sum_j A[i][j] * p[j]

    # Let's implement with scalar loops using SSE2 for the inner products.

    # Compute s first
    # s[j] for j = 0..m-1

    # Initialize all s[j] to 0
    # We can loop j from 0 to m-1 and set s[j] = 0

    # Let's use a loop to initialize s
    # rax will be used as loop counter
    # r14 = A, r15 = s, r13 = n, r12 = m, r11 = r

    # Initialize s[0..m-1] = 0
    # Use xmm for vector stores of zeros

    # Let's zero s using a loop
    movq $0, %rax
    xorpd %xmm0, %xmm0  # xmm0 = 0.0

    .Lzero_s_loop:
    cmpq %r12, %rax
    jge .Lzero_s_done
    movupd %xmm0, (%r15, %rax, 8)
    addq $1, %rax
    jmp .Lzero_s_loop

    .Lzero_s_done:

    # Now compute s[j] = sum_i A[i*m+j] * r[i]
    # j from 0 to m-1
    # For each j, we do a dot product of column j with r

    movq $0, %rax  # rax = j

    .Ls_j_loop:
    cmpq %r12, %rax
    jge .Ls_done

    # For this j (in rax), compute s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    # A[i*m + j] is at A + i*m + j, which is r14 + i*8*m + j*8

    # Let's use a dot product loop
    # i from 0 to n-1
    movq $0, %rbx  # rbx = i (but rbx is q pointer... let me use another register)

    # Wait, rbx is q. Let me use different registers.
    # Let me re-plan register usage:
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = s
    # rbx = q
    # r11 = r
    # We need: p pointer. Let me load it.

    # p was in r9 originally. Let me save it.
    # Actually, let me reload p from the saved stack or just keep track.

    # Let me restart with cleaner register assignment.

    # This is getting complicated. Let me rewrite more carefully.

    # Let me just do a clean implementation.

    # I'll use:
    # r12 = m
    # r13 = n  
    # r14 = A pointer
    # r15 = s pointer
    # rbx = q pointer
    # r11 = r pointer
    # r10 = p pointer
    # rax = loop var 1
    # rcx = loop var 2
    # rdx = temp
    # rdi, rsi, rdx, rcx, r8, r9 are clobbered anyway after we extract values

    # Let me load p into r10
    # p was originally in r9

    # But we already clobbered some things. Let me just reload from stack or be careful.

    # Actually, the original parameters:
    # rdi = m -> saved to r12
    # rsi = n -> saved to r13
    # rdx = A -> saved to r14
    # rcx = s -> saved to r15
    # r8 = q -> saved to rbx
    # r9 = p -> let me save this
    # [rsp+8] = r -> saved to r11

    # I need to save p. Let me do that properly at the start.

    # Let me redo this more carefully. I'll write a cleaner version.

    # Let me just write the whole thing cleanly in one go.

    # For now, let me abort this partial approach and write from scratch cleanly.

    # Clean implementation:

    # Save all callee-saved registers we use
    # We need: rbx, r12-r15

    # Parameters (at entry):
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8 = q
    # r9 = p
    # [rsp+8] = r

    # Let me redo from the top with a fresh, clean approach.

    # Actually, let me just continue but fix the register usage.

    # p was in r9. Let me save it to r10.
    movq %r9, %r10  # r10 = p

    # Now for s computation:
    # j in 0..m-1 (using rax)
    #   s[j] currently 0
    #   For i in 0..n-1 (using rcx):
    #     s[j] += A[i*m + j] * r[i]
    #     A[i*m + j] is at (r14 + i*8*m + j*8)

    movq $0, %rax  # rax = j

    .Ls_j_loop:
    cmpq %r12, %rax
    jge .Ls_done

    # Compute s[j] += sum over i
    # Initialize accumulator
    xorpd %xmm0, %xmm0  # accumulator = 0

    movq $0, %rcx  # rcx = i

    # Pointer to A[j] for i=0: r14 + j*8
    # As i increases, A[i*m+j] = r14 + i*m*8 + j*8
    # So address = r14 + j*8 + i*m*8

    # Let's compute base = r14 + rax*8 (this is A[0*m + j])
    # Then each step adds m*8

    leaq (%r14, %rax, 8), %rdi  # rdi = A[j] (i=0, row 0, col j)

    # r pointer is r11, r[i] = r11 + i*8

    .Ls_i_loop:
    cmpq %r13, %rcx
    jge .Ls_i_done

    # Load A[i*m + j]
    movsd (%rdi), %xmm1
    # Load r[i]
    movsd (%r11, %rcx, 8), %xmm2
    # Multiply
    mulsd %xmm2, %xmm1
    # Add to accumulator
    addsd %xmm1, %xmm0

    # Advance pointers
    # rdi += m*8
    leaq (%rdi, %r12, 8), %rdi  # This would be rdi + m*8, but wait...
    # Actually: A[(i+1)*m + j] = A[i*m + j] + m*8
    # So: leaq (%rdi, %r12, 8), %rdi is wrong because that computes rdi + r12*8
    # Which is exactly what we want! rdi_new = rdi + r12*8. But we need to be careful:
    # leaq (%rdi, %r12, 8), %rdi computes rdi + r12*8. Yes that's correct.

    # Hmm wait, but r12 is m, and each row is m doubles = m*8 bytes.
    # So A[(i+1)*m + j] - A[i*m + j] = m*8. Yes.

    incq %rcx
    jmp .Ls_i_loop

    .Ls_i_done:
    # Store s[j] = accumulator
    movsd %xmm0, (%r15, %rax, 8)

    incq %rax
    jmp .Ls_j_loop

    .Ls_done:

    # Now compute q = A * p
    # q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
    # i in 0..n-1

    movq $0, %rax  # rax = i

    # Initialize q[0..n-1] = 0? No, we'll compute them directly.

    .Lq_i_loop:
    cmpq %r13, %rax
    jge .Lq_done

    # For row i, compute q[i] = dot product of A[i][0..m-1] with p[0..m-1]
    xorpd %xmm0, %xmm0  # accumulator = 0

    # A[i*m + 0] = r14 + i*m*8
    leaq (%r14, %rax, 8), %rdi  # rdi = A[i*m] (start of row i)

    # But we need A[i*m + j] for j = 0..m-1
    # Row i starts at r14 + i*m*8
    # So base = r14 + rax*r12*8

    # Let me compute it properly:
    # offset = i * m * 8 = rax * r12 * 8
    # We can use: leaq with scale? rax*r12*8... 

    # Let's compute row_base = r14 + rax * (r12 * 8)
    # rax * r12 * 8 = (rax * r12) * 8

    movq %rax, %rcx
    imulq %r12, %rcx
    leaq (%r14, %rcx, 8), %rdi  # rdi = A[i*m]

    # Now p[j] for j = 0..m-1, p is at r10

    movq $0, %rcx  # rcx = j

    .Lq_j_loop:
    cmpq %r12, %rcx
    jge .Lq_j_done

    # Load A[i*m + j]
    movsd (%rdi, %rcx, 8), %xmm1
    # Load p[j]
    movsd (%r10, %rcx, 8), %xmm2
    # Multiply
    mulsd %xmm2, %xmm1
    # Add to accumulator
    addsd %xmm1, %xmm0

    incq %rcx
    jmp .Lq_j_loop

    .Lq_j_done:
    # Store q[i] = accumulator
    movsd %xmm0, (%rbx, %rax, 8)

    incq %rax
    jmp .Lq_i_loop

    .Lq_done:

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
