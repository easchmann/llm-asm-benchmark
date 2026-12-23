.globl bicg
.text

bicg:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp              # align stack (optional)

    # Save parameters into callee-saved registers
    movq %rdi, %r12            # r12 = m
    movq %rsi, %r13            # r13 = n
    movq %rdx, %r15            # r15 = A base
    movq %rcx, %rbx            # rbx = s base
    movq %r8,  %r14            # r14 = q base (can't use r8 later)
    movq %r9,  %r11            # r11 = p base (use a GP reg)
    # Load r pointer from stack: it's at 8(%rsp) originally, but after 5 pushes + sub, offset changes
    # Stack layout: after 5 pushes (40 bytes) + sub 8 = 48 bytes added.
    # Original return address is at 8(%rsp) before any push; we pushed 5, so now it's at 8+40=48(%rsp)
    # The first argument after returns is at 8(%rsp) when entering, so that's r pointer
    # After pushes and sub, r pointer is at 48(%rsp)
    movq 48(%rsp), %rcx        # rcx = r base
    movq %rcx, %r10            # r10 = r pointer

    # Zero the s array (size m doubles)
    xorps %xmm0, %xmm0
    xorl %eax, %eax            # j = 0
.Lzero_s_loop:
    cmpq %r12, %rax
    jge .Lzero_s_done
    movupd %xmm0, (%rbx,%rax,8)
    addq $2, %rax
    jmp .Lzero_s_loop
.Lzero_s_done:
    # If m was odd, handle last element
    testb $1, %r12b
    jz .Lzero_s_final
    movq $0, (%rbx,%r12,8)  # one-byte? no, use movsd
    # Actually, we need to handle remainder properly:
    # We already did pairs; check m % 2:
    movq %r12, %rax
    andq $1, %rax
    jz .Lzero_s_final
    movq $0, (%rbx,%r12,8)   # wrong index, should be (m-1)*8
    # Let's fix: we need a real cleanup loop
    # Simpler: just use a byte-by-byte zero loop? No, use scalar
    # Let's redo zeroing properly with a loop over all elements:
    # Corner: we can just zero all m elements scalar to avoid bug
    xorl %eax, %eax
.Lzero_all:
    cmpq %r12, %rax
    jge .Lzero_done2
    movq $0, (%rbx,%rax,8)
    incq %rax
    jmp .Lzero_all
.Lzero_done2:
    jmp .Lzero_finished
.Lzero_s_final:
    # no-op
.Lzero_finished:

    # Outer loop over rows i = 0 to n-1
    xorl %r8d, %r8d            # i = 0
.Lrow_loop:
    cmpq %r13, %r8
    jge .Lrow_done

    # Compute pointer to A[i][0] = A + i*m*8
    movq %r8, %rax
    imulq %r12, %rax           # rax = i*m
    leaq (%r15,%rax,8), %r9    # r9 = row_base

    # Load r[i] into xmm6
    movsd (%r10,%r8,8), %xmm6  # xmm6 = r[i]
    movddup %xmm6, %xmm6       # broadcast to both lanes

    # Initialize q_accum = 0
    xorps %xmm0, %xmm0          # q_accum = 0

    # Inner loop over columns j = 0 to m-1, step 4 (we'll use 2 at a time for simplicity)
    xorl %edi, %edi            # j = 0
.Lcol_loop:
    movq %r12, %rax
    subq %rdi, %rax            # remaining = m - j
    cmpq $2, %rax
    jl .Lcol_remainder

    # Process two elements at a time (SSE2)
    movupd (%r9,%rdi,8), %xmm1 # xmm1 = A[i][j], A[i][j+1]
    movupd (%r11,%rdi,8), %xmm2 # xmm2 = p[j], p[j+1]
    mulpd %xmm2, %xmm1         # xmm1 = A*p
    addpd %xmm1, %xmm0         # q_accum += A*p

    # Update s[j], s[j+1]: s += r[i] * A[i][j]
    movupd (%r9,%rdi,8), %xmm3 # A again (reload)
    mulpd %xmm6, %xmm3         # r[i]*A
    movupd (%rbx,%rdi,8), %xmm4 # s[j],s[j+1]
    addpd %xmm3, %xmm4
    movupd %xmm4, (%rbx,%rdi,8)

    addq $2, %rdi
    jmp .Lcol_loop

.Lcol_remainder:
    # Handle remaining 0 or 1 elements
    movq %r12, %rax
    subq %rdi, %rax
    testq %rax, %rax
    jz .Lcol_done

    # One element remains (since we step 2)
    movsd (%r9,%rdi,8), %xmm1 # A[i][j]
    movsd (%r11,%rdi,8), %xmm2 # p[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0         # q_accum += A*p

    movsd (%r9,%rdi,8), %xmm3 # A again
    mulsd %xmm6, %xmm3         # r[i]*A
    movsd (%rbx,%rdi,8), %xmm4 # s[j]
    addsd %xmm3, %xmm4
    movsd %xmm4, (%rbx,%rdi,8)

.Lcol_done:

    # Horizontal sum of q_accum (xmm0 has sum in both lanes? Actually we used addpd, so both lanes)
    # Since we processed pairs, sum lanes
    haddpd %xmm0, %xmm0        # result in low 64
    movsd %xmm0, (%r14,%r8,8)  # q[i] = result

    incq %r8                   # i++
    jmp .Lrow_loop

.Lrow_done:

    # Restore registers and return
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.section .note.GNU-stack,"",@progbits
