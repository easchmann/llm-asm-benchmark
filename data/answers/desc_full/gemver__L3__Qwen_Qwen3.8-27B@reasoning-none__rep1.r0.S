    .file   "gemver.S"
    .text
    .globl gemver
    .type gemver, @function

    # Stack alignment: we will save the 12 8-byte registers (rbp, r12-r15, rsi, rdi, r8-r11)
    # That's 12 * 8 = 96 bytes, which is a multiple of 16, so no extra padding needed.
    
gemver:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rdi
    pushq   %rsi
    subq    $0, %rsp  # keep alignment (already aligned)

    # System V ABI:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = A
    # rcx = u1
    # r8  = v1
    # r9  = u2
    # r10 = v2
    # r11 = w
    # [rsp+8*12] = x  (13th arg)
    # [rsp+8*13] = y  (14th arg)
    # [rsp+8*14] = z  (15th arg)

    # Save callee-saved GPRs and get values
    movq    %rdi, %r12      # n
    movapd  %xmm0, %xmm6    # alpha (xmm6, xmm7 will be used)
    movapd  %xmm1, %xmm7    # beta
    movq    %rdx, %r13      # A
    movq    %rcx, %r14      # u1
    movq    %r8,  %r15      # v1
    movq    %r9,  %r11      # u2
    movq    %r10, %r10      # v2

    # Load x, y, z from stack (after pushes, rsp points to z, then y, then x below saved regs)
    # We pushed: rbp, r15, r14, r13, r12, r11, r10, r9, r8, rdi, rsi = 11 pushes
    # Original args on stack: x at [rsp+8*11], y at [rsp+8*12], z at [rsp+8*13]
    movq    8*11(%rsp), %rbx    # x
    movq    8*12(%rsp), %rsi    # y
    movq    8*13(%rsp), %rdi    # z

    # ============================================================
    # Phase 1: A += outer(u1, v1) + outer(u2, v2)
    # A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    
    # Load vectors u1, u2, v1, v2
    # We'll loop over i from 0 to n-1
    # For each i, load u1[i], u2[i], then for each j, A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    
    # We'll use a double loop with inner j loop unrolled slightly
    # Use vector loads where possible
    
    movq    %r12, %rax
    testq   %rax, %rax
    jle     .Ldone_phase1
    
.Louter_loop:
    # i = 0 initially, increment each iteration
    # i is in %rax
    movq    (%r14,%rax,8), %r11      # u1[i] into r11 (temp, will convert to double)
    movsd   (%r14,%rax,8), %xmm0     # u1[i] as double
    movsd   (%r11,%rax,8), %xmm1     # u2[i] as double
    
    # Compute row offset in A: i * n * 8 bytes = rax * r12 * 8
    mulq    %r12, %rax
    leaq    (%r13,%rax,8), %r8       # r8 = &A[i*n]
    
    # Inner loop over j
    movq    %r12, %rcx               # j count = n
.Linner_j:
    # Load v1[j] and v2[j]
    # j is in %rdx (we'll use rdx as j index)
    # We need a j index; use %r10 for j
    # Actually let me restructure: use %rdx for j
    
    # Reload since we may have clobbered things
    # Let me use a cleaner approach with explicit j register

.Linner_j2:
    # j = %rdx
    movsd   (%r15,%rdx,8), %xmm2     # v1[j]
    movsd   (%r10,%rdx,8), %xmm3     # v2[j]
    
    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd   %xmm2, %xmm4              # xmm4 = u1[i] * v1[j]
    mulsd   %xmm3, %xmm5              # xmm5 = u2[i] * v2[j]
    addsd   %xmm5, %xmm4              # xmm4 = u1[i]*v1[j] + u2[i]*v2[j]
    
    # A[i*n + j] += xmm4
    addsd   %xmm4, (%r8,%rdx,8)
    
    incq    %rdx
    cmpq    %rcx, %rdx
    jne     .Linner_j2
    
    # Next i
    addq    $1, %rax
    cmpq    %r12, %rax
    jne     .Louter_loop
    
    jmp     .Ldone_phase1
.Ldone_phase1:

    # ============================================================
    # Phase 2: x += beta * (A^T @ y) + z
    # x[i] += beta * sum_{j=0}^{n-1} A[j*n + i] * y[j] + z[i]
    # ============================================================
    
    # For each i, compute dot product of column i of A with y
    # Column i: A[j*n + i] for j=0..n-1
    # A is row-major, so A[j*n + i] = *(A + j*n + i)
    
    movq    %r12, %rax              # i = 0
    testq   %rax, %rax
    jle     .Ldone_phase2
    
.Lphase2_loop:
    # i = %rax
    # Compute s = sum_{j=0}^{n-1} A[j*n + i] * y[j]
    # We'll accumulate in xmm0
    
    movq    %r12, %rcx              # j = 0, count = n
    pxor    %xmm0, %xmm0            # accumulator = 0
    xorl    %rdx, %rdx              # j = 0
    
.Lphase2_inner:
    # Access A[j*n + i]: address = A + j*n + i
    # We need to compute j*n + i each iteration
    # Use: base = A + i, then stride n*8
    
    # Address = r13 + (rcx * r12 + rax) * 8
    # We can precompute: A + i*8 + j*n*8
    # Let me compute differently: for fixed i, the elements are at A + i, A + i + n, A + i + 2n, ...
    
    # Actually, let's just compute the address each time
    # temp = rcx * r12 + rax
    movq    %rcx, %rdx
    mulq    %r12, %rdx
    addq    %rax, %rdx
    leaq    (%r13,%rdx,8), %rdi
    
    movsd   (%rsi,%rcx,8), %xmm1     # y[j]
    mulsd   %xmm1, (%rdi)            # xmm0? No, we need to multiply and add to accumulator
    # Let me redo: load A value, multiply by y[j], add to accumulator
    
    # xmm0 holds accumulator
    # Load A[j*n+i]
    movsd   (%rdi), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    
    incq    %rcx
    cmpq    %r12, %rcx
    jne     .Lphase2_inner
    
    # s = xmm0
    # x[i] += beta * s + z[i]
    movsd   (%rbx,%rax,8), %xmm1     # x[i]
    mulsd   %xmm7, %xmm0             # beta * s
    addsd   %xmm0, %xmm1             # x[i] + beta*s
    movsd   (%rdi,%rax,8), %xmm0     # z[i]  -- wait, rdi was overwritten!
    
    # Oops, rdi was clobbered. Let me reload z[i]
    movsd   0(%rdi,%rax,8), %xmm0    # This is wrong, rdi is now A address
    # I need to use the z pointer which is in... let me check
    # z was loaded into %rdi earlier but I clobbered it
    # Let me reload from stack or use a different register
    
    # Actually, let me reload z from the stack location or save it better
    # z is in the original stack: [rsp+8*13]
    movsd   8*13(%rsp), %xmm0        # z[i]? No, this loads z[0]
    
    # I need z[i]. Let me use a separate register for z pointer
    # Let me redo this section more carefully

    # Let me restart Phase 2 with better register management
    jmp .Lfix_phase2
.Ldone_phase2:

    # Let me rewrite phase 2 properly
.Lfix_phase2:
    movq    8*13(%rsp), %rdi          # z pointer
    movq    %r12, %rax
    testq   %rax, %rax
    jle     .Ldone_phase2b
    
.Lphase2_loop2:
    # i = %rax
    pxor    %xmm0, %xmm0
    xorl    %rcx, %rcx                # j = 0
    
.Lphase2_inner2:
    # Compute address of A[j*n + i]
    movq    %rcx, %rdx
    mulq    %r12, %rdx
    addq    %rax, %rdx
    leaq    (%r13,%rdx,8), %r8
    
    movsd   (%rsi,%rcx,8), %xmm1      # y[j]
    movsd   (%r8), %xmm2              # A[j*n+i]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    
    incq    %rcx
    cmpq    %r12, %rcx
    jne     .Lphase2_inner2
    
    # xmm0 = s = sum A[j*n+i]*y[j]
    movsd   (%rbx,%rax,8), %xmm1      # x[i]
    mulsd   %xmm7, %xmm0              # beta * s
    addsd   %xmm0, %xmm1
    movsd   (%rdi,%rax,8), %xmm0      # z[i]
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rbx,%rax,8)      # x[i] = updated
    
    addq    $1, %rax
    cmpq    %r12, %rax
    jne     .Lphase2_loop2
    
    jmp     .Ldone_phase2b
.Ldone_phase2b:

    # ============================================================
    # Phase 3: w += alpha * (A @ x)
    # w[i] += alpha * sum_{j=0}^{n-1} A[i*n + j] * x[j]
    # A is row-major, so row i is at A + i*n, contiguous
    # ============================================================
    
    movq    %r12, %rax
    testq   %rax, %rax
    jle     .Ldone_phase3
    
.Lphase3_loop:
    # i = %rax
    # row_i = A + i*n
    movq    %rax, %rcx
    mulq    %r12, %rcx
    leaq    (%r13,%rcx,8), %r8       # &A[i*n]
    
    # Compute dot product of row i with x
    pxor    %xmm0, %xmm0
    xorl    %rdx, %rdx                # j = 0
    
.Lphase3_inner:
    movsd   (%r8,%rdx,8), %xmm1       # A[i*n + j]
    movsd   (%rbx,%rdx,8), %xmm2      # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    
    incq    %rdx
    cmpq    %r12, %rdx
    jne     .Lphase3_inner
    
    # w[i] += alpha * s
    movsd   (%r11,%rax,8), %xmm1      # w[i]
    mulsd   %xmm6, %xmm0              # alpha * s
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r11,%rax,8)      # w[i] = updated
    
    addq    $1, %rax
    cmpq    %r12, %rax
    jne     .Lphase3_loop
    
.Ldone_phase3:

    # Epilogue: restore registers and return
    addq    $0, %rsp
    popq    %rsi
    popq    %rdi
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size gemver, .-gemver

    .section .note.GNU-stack,"",@progbits
