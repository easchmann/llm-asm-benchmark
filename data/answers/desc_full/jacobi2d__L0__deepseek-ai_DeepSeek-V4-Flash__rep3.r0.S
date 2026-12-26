# jacobi2d.S
# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V calling convention:
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
# Uses SSE2, AVX, AVX2 instructions.

    .text
    .globl jacobi2d

# Internal defines
# rdi: tsteps (loop counter for outer time loop)
# rsi: n
# rdx: pointer A
# rcx: pointer B
# r8 : n-1 (for j loop bound)
# r9 : interior rows count = n-2
# r10: index pointer for rows
# r11: index pointer for cols
# xmm0: 0.2 constant
# ymm0-ymm7: work registers

jacobi2d:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $8, %rsp          # align stack (optional)

    # Compute constants
    lea    -1(%rsi), %r8     # r8 = n-1
    lea    -2(%rsi), %r9     # r9 = n-2 (interior rows)

    # Load 0.2 into xmm0
    movsd  .Lscale(%rip), %xmm0

    # Outer time loop
.Ltloop:
    test   %rdi, %rdi
    jz     .Ldone
    dec    %rdi              # tsteps--

    # ------------------------------------------------------------
    # Phase 1: Compute B from A
    # for i = 1 .. n-2
    #   for j = 1 .. n-2
    #     B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    # ------------------------------------------------------------
    lea    1(%rsi), %rax     # stride = n (elements per row)
    mov    %rsi, %r12        # n
    lea    (%rdx,%r12,8), %r13  # A + n    -> pointer to A[1][0]
    lea    (%rcx,%r12,8), %r14  # B + n    -> pointer to B[1][0]
    xor    %r10, %r10        # i = 0 (relative to interior rows)

.LrowB:
    cmp    %r9, %r10
    jge    .LdoneB

    # A[i][0], A[i+1][0], A[i+2][0] pointers
    lea    (%r13,%r10,8), %rax   # A[i][0]
    lea    (%rax,%r12,8), %rbx   # A[i+1][0]
    lea    (%rbx,%r12,8), %rcx   # A[i+2][0] (for A[(i+1)+1][0] actually i+2, but we handle)

    lea    (%r14,%r10,8), %r11   # B[i][0]

    xor    %r15, %r15        # j = 0 (relative interior)

.LcolB:
    cmp    %r8, %r15
    jge    .LnextBrow

    # Load A[i][j], A[i][j-1], A[i][j+1], A[i+1][j], A[i-1][j]
    movsd  (%rax,%r15,8), %xmm1   # A[i][j]
    movsd  -8(%rax,%r15,8), %xmm2 # A[i][j-1]
    movsd  8(%rax,%r15,8), %xmm3  # A[i][j+1]
    movsd  (%rbx,%r15,8), %xmm4   # A[i+1][j]
    # A[i-1][j] is in previous row:
    lea    -0(%rax,%r15,8), %r13d # temp: just use previous row pointer
    # quicker: use precomputed previous row pointer
    lea    (%r13,%r10,8), %rdx    # A[i-1][0] = A + (i-1)*n
    # but we need general pointer; use saved previous row
    # Since we loop i from 1, we can keep a previous pointer
    # We'll handle by recomputing: A[(i-1)*n + j] = A + (i-1)*n + j
    # So compute A[(i-1)*n + j]:
    mov    %r10, %rcx
    dec    %rcx
    imul   %r12, %rcx
    lea    (%rdx,%rcx,8), %r13    # pointer to A[i-1][0]
    movsd  (%r13,%r15,8), %xmm5   # A[i-1][j]

    # Sum: xmm1+xmm2+xmm3+xmm4+xmm5
    addsd  %xmm2, %xmm1
    addsd  %xmm3, %xmm1
    addsd  %xmm4, %xmm1
    addsd  %xmm5, %xmm1
    mulsd  %xmm0, %xmm1           # *0.2
    movsd  %xmm1, (%r11,%r15,8)   # B[i][j]

    inc    %r15
    jmp    .LcolB

.LnextBrow:
    inc    %r10
    add    %r12, %r13             # move A row pointer to next
    add    %r12, %r14             # move B row pointer to next
    jmp    .LrowB
.LdoneB:

    # ------------------------------------------------------------
    # Phase 2: Compute A from B (same pattern, swap roles)
    # for i = 1 .. n-2
    #   for j = 1 .. n-2
    #     A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    # ------------------------------------------------------------
    lea    (%rcx,%r12,8), %r13    # B + n (since rcx now B, because we used rcx in loop? careful: rcx was clobbered above)
    # Actually rcx holds B base pointer after we used it, but we saved original in rcx? We'll refetch.
    mov    %rcx, %r13             # B
    lea    (%rdx,%r12,8), %r14    # A + n (for A rows)
    # fix: we need fresh registers, since previous clobbered.
    # Let's map: r13 = B base, r14 = A base for interior.
    # We'll rebuild without using clobbered regs.

    # Reset pointers: 
    mov    %rcx, %r13             # B base
    mov    %rdx, %r14             # A base
    lea    (%r13,%r12,8), %r13    # B + n
    lea    (%r14,%r12,8), %r14    # A + n

    xor    %r10, %r10             # i = 0

.LrowA:
    cmp    %r9, %r10
    jge    .LdoneA

    # B[i][0]
    lea    (%r13,%r10,8), %rax    # B[i][0]
    lea    (%rax,%r12,8), %rbx    # B[i+1][0]
    lea    (%r14,%r10,8), %r11    # A[i][0]

    xor    %r15, %r15             # j = 0

.LcolA:
    cmp    %r8, %r15
    jge    .LnextArow

    movsd  (%rax,%r15,8), %xmm1   # B[i][j]
    movsd  -8(%rax,%r15,8), %xmm2 # B[i][j-1]
    movsd  8(%rax,%r15,8), %xmm3  # B[i][j+1]
    movsd  (%rbx,%r15,8), %xmm4   # B[i+1][j]
    # B[i-1][j]
    mov    %r10, %rcx
    dec    %rcx
    imul   %r12, %rcx
    lea    (%r13,%rcx,8), %rdx    # B[i-1][0]
    movsd  (%rdx,%r15,8), %xmm5   # B[i-1][j]

    addsd  %xmm2, %xmm1
    addsd  %xmm3, %xmm1
    addsd  %xmm4, %xmm1
    addsd  %xmm5, %xmm1
    mulsd  %xmm0, %xmm1
    movsd  %xmm1, (%r11,%r15,8)   # A[i][j]

    inc    %r15
    jmp    .LcolA

.LnextArow:
    inc    %r10
    add    %r12, %r13
    add    %r12, %r14
    jmp    .LrowA
.LdoneA:

    jmp    .Ltloop

.Ldone:
    add    $8, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

.section .rodata
.Lscale:
    .double 0.2
