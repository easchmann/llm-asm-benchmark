    .text
    .globl bicg
    .type bicg, @function

bicg:
    # void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
    # System V ABI:
    # rdi = m
    # rsi = n
    # rdx = A (const double *)
    # rcx = s (double *)
    # r8  = q (double *)
    # r9  = p (const double *)
    # [rsp+8] = r (const double *)
    
    # Save caller-saved registers and set up stack
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    
    # Load r pointer from stack (7th arg)
    movq    56(%rbp), %r15   # r (double *)
    
    # Now we have:
    # %rdi = m
    # %rsi = n
    # %rdx = A
    # %rcx = s
    # %r8  = q
    # %r9  = p
    # %r15 = r
    
    # We need to compute:
    # s = A^T * r  (s is m-element vector)
    # q = A * p    (q is n-element vector)
    
    # Let's compute s first: s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    # Then compute q: q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
    
    # Since m and n are runtime values, we need loops.
    
    # For s[j]: iterate i from 0 to n-1, accumulate A[i*m + j] * r[i]
    # For q[i]: iterate j from 0 to m-1, accumulate A[i*m + j] * p[j]
    
    # We can do both in a combined way or separately. Let's do them separately for clarity.
    
    # === Compute s = A^T * r ===
    # s has m elements. For each j in [0, m):
    #   s[j] = 0
    #   for i in [0, n):
    #     s[j] += A[i*m + j] * r[i]
    
    # To be more efficient, we can restructure: for each i, add A[i*m + j] * r[i] to s[j] for all j.
    # This way we process A row by row.
    
    # Initialize s to zero
    movq    %rcx, %r12       # r12 = s
    movq    %rdi, %r13       # r13 = m
    movq    %rsi, %r14       # r14 = n
    
    # Set s to zero
    movq    $0, %rcx         # count = 0
    testq   %r13, %r13
    jz      .Ls_init_done
.Ls_init_loop:
    movsd   $0.0, 8*(%r12)   # This is wrong; let me fix
    # Actually let me redo this properly
    
    # Let me restart the register assignments more carefully.
    # We have the original arguments saved in rbp frame.
    
    # Let me reload them cleanly.
    movq    16(%rbp), %rdi    # m
    movq    24(%rbp), %rsi    # n
    movq    32(%rbp), %rdx    # A
    movq    40(%rbp), %rcx    # s
    movq    48(%rbp), %r8     # q
    movq    56(%rbp), %r9     # p  -- wait, p is 6th arg, r is 7th
    # Actually with push %rbp, the offsets shift. Let me recalculate.
    # After push %rbp, movq %rsp,%rbp:
    # rbp+0: saved rbp
    # rbp-8: pushed r15
    # rbp-16: pushed r14
    # rbp-24: pushed r13
    # rbp-32: pushed r12
    # rbp-40: pushed rbx
    # rbp+8:  7th arg (r)
    # rbp+16: 1st arg (m)
    # rbp+24: 2nd arg (n)
    # rbp+32: 3rd arg (A)
    # rbp+40: 4th arg (s)
    # rbp+48: 5th arg (q)
    # rbp+56: 6th arg (p)
    # rbp+64: 7th arg (r) -- wait no, the 7th arg was at [rsp+8] before the pushes.
    
    # Let me re-examine. In System V, the first 6 integer args are in rdi, rsi, rdx, rcx, r8, r9.
    # The 7th arg is on the stack at [rsp+8] at function entry (after the return address? No, [rsp+0] is return addr, [rsp+8] is 7th arg).
    # Actually in System V, the caller pushes the 7th+ args, and the 7th arg is at [rsp+0] relative to the stack before the call, which after the call instruction (which pushes return address) is at [rsp+8].
    
    # At function entry:
    # [rsp+0] = return address
    # [rsp+8] = 7th arg (r)
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    
    # After push %rbp; movq %rsp, %rbp:
    # rbp points to saved rbp (at [rsp+0] before push, now at rbp-8... wait)
    # Actually: push %rbp makes rsp = rsp - 8, stores old rbp at [rsp]. Then movq %rsp, %rbp makes rbp = rsp.
    # So rbp points to the saved rbp. The 7th arg is at rbp+8.
    
    # After pushing r15, r14, r13, r12, rbx (5 pushes):
    # rsp has decreased by 40. But rbp still points to the same place.
    # So the 7th arg (r) is at rbp+8.
    
    # Let me redo from scratch with clean logic.
    
    # I'll restart the function body.
    
    .Lstart:
    # Reload all args from the stack frame. At .Lstart, rbp points to saved rbp.
    # 7th arg (r) is at rbp+8.
    # m at rbp+16, n at rbp+24, A at rbp+32, s at rbp+40, q at rbp+48, p at rbp+56.
    
    movq    16(%rbp), %rdi    # m
    movq    24(%rbp), %rsi    # n
    movq    32(%rbp), %rdx    # A
    movq    40(%rbp), %rcx    # s
    movq    48(%rbp), %r8     # q
    movq    56(%rbp), %r9     # p
    movq    8(%rbp), %r15     # r
    
    movq    %rdi, %r13        # r13 = m
    movq    %rsi, %r14        # r14 = n
    movq    %rdx, %r12        # r12 = A
    
    # === Compute s = A^T * r ===
    # Initialize s to 0
    xorq    %rcx, %rcx        # index
    movq    40(%rbp), %rax    # s pointer
    testq   %r13, %r13
    jz      .Ls_init_done
.Ls_init_loop:
    movsd   $0.0, (%rax)
    addq    $8, %rax
    incq    %rcx
    cmpq    %r13, %rcx
    jne     .Ls_init_loop
.Ls_init_done:
    
    # Now for each row i of A (0 to n-1), add A[i*m + j] * r[i] to s[j] for j=0..m-1
    # Outer loop: i = 0 to n-1
    xorq    %rcx, %rcx        # i
    testq   %r14, %r14
    jz      .Ls_done
    
    movq    40(%rbp), %rax    # s pointer
.Ls_outer:
    # Load r[i]
    movq    %rcx, %rdx
    salq    %rdx, 3           # rdx = i * 8
    addq    %r15, %rdx        # rdx = &r[i]
    movsd   (%rdx), %xmm0     # xmm0 = r[i]
    
    # Inner loop: j = 0 to m-1
    # A[i*m + j] is at A + (i*m + j) * 8
    # Let's compute base = A + i*m
    movq    %rcx, %rdx
    movq    %r13, %rsi
    mulq    %rsi              # rdx:rdx = i * m (i is in rcx, but wait, i*m)
    # Actually: rcx = i, r13 = m, so i*m:
    movq    %rcx, %rdx
    mulq    %r13              # rdx = i * m (low 64 bits, but i and m are small enough that we just use 64-bit)
    # Hmm, i*m might overflow 64 bits? Unlikely for reasonable sizes, but let's be safe.
    # Actually mulq does 64x64 -> 128 in rdx:rax. Let me use a different approach.
    # Let me use a running pointer for A row start.
    
    # Restart: use a pointer to the current row of A.
    # Let me restructure.
    
    # I'll use:
    # r12 = A
    # r13 = m
    # r14 = n
    # For row i, the row starts at A + i*m*8. Let me precompute this with a running offset.
    
    # Let me redo the s computation more carefully.
    # I'll use:
    #   rbp+8  = r
    #   r12 = A
    #   r13 = m
    #   r14 = n
    #   rax = s (will iterate)
    
    # Actually, let me just write it straightforwardly with indices.
    
    # s[j] = sum over i of A[i*m+j] * r[i]
    # We'll do: for i in 0..n-1: for j in 0..m-1: s[j] += A[i*m+j]*r[i]
    
    # This is fine. Let me use:
    # i in rcx (outer)
    # j in rdx (inner)
    # s pointer in rax, A row pointer in rbx
    
    # Reset
    xorq    %rcx, %rcx        # i = 0
    testq   %r14, %r14
    jz      .Ls_done
    movq    40(%rbp), %rax    # rax = s
    movq    %r12, %rbx        # rbx = A
    
.Ls_row_loop:
    # rbx points to A[i*m], the start of row i
    # Load r[i]
    movq    %rcx, %rdx
    salq    %rdx, 3
    addq    %r15, %rdx
    movsd   (%rdx), %xmm0     # xmm0 = r[i]
    
    # Inner loop over j
    xorq    %rdx, %rdx        # j = 0
    testq   %r13, %r13
    jz      .Ls_next_row
.Ls_inner_loop:
    # A[i*m + j] is at rbx + j*8
    # s[j] is at rax + j*8
    leaq    8*(%rbx, %rdx, 1), %rsi
    leaq    8*(%rax, %rdx, 1), %rdi
    movsd   (%rsi), %xmm1     # xmm1 = A[i*m+j]
    mulsd   %xmm1, %xmm0      # xmm0 = A[i*m+j] * r[i]
    addsd   (%rdi), %xmm0     # xmm0 = s[j] + A[i*m+j]*r[i]
    movsd   %xmm0, (%rdi)     # s[j] = xmm0
    incq    %rdx
    cmpq    %r13, %rdx
    jne     .Ls_inner_loop
    
.Ls_next_row:
    # Advance rbx by m*8
    movq    %r13, %rdx
    salq    %rdx, 3           # dxb = m*8
    addq    %rdx, %rbx
    # Increment i
    incq    %rcx
    cmpq    %r14, %rcx
    jne     .Ls_row_loop
    
.Ls_done:
    
    # === Compute q = A * p ===
    # q[i] = sum over j of A[i*m+j] * p[j]
    # for i in 0..n-1:
    #   q[i] = 0
    #   for j in 0..m-1:
    #     q[i] += A[i*m+j] * p[j]
    
    # Let me use:
    # i in rcx
    # j in rdx
    # q in rax, A row in rbx, p in r9 (from stack: r9 = p)
    
    movq    56(%rbp), %r9     # p
    xorq    %rcx, %rcx        # i = 0
    testq   %r14, %r14
    jz      .Lq_done
    movq    48(%rbp), %rax    # q
    movq    %r12, %rbx        # A
    
.Lq_row_loop:
    # rbx = &A[i*m]
    # Compute dot product of A row i with p
    xorpd   %xmm0, %xmm0      # xmm0 = 0 (accumulator)
    xorq    %rdx, %rdx        # j = 0
    testq   %r13, %r13
    jz      .Lq_next_row
.Lq_inner_loop:
    leaq    8*(%rbx, %rdx, 1), %rsi
    leaq    8*(%r9, %rdx, 1), %rdi
    movsd   (%rsi), %xmm1     # A[i*m+j]
    movsd   (%rdi), %xmm2     # p[j]
    mulsd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    incq    %rdx
    cmpq    %r13, %rdx
    jne     .Lq_inner_loop
    
    # Store q[i] = xmm0
    movsd   %xmm0, (%rax)
    
    # Advance
    movq    %r13, %rdx
    salq    %rdx, 3
    addq    %rdx, %rbx
    addq    $8, %rax
    incq    %rcx
    cmpq    %r14, %rcx
    jne     .Lq_row_loop
    
.Lq_done:
    
    # Epilogue
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
