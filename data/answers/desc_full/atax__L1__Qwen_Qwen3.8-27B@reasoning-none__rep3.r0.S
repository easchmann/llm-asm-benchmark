# atax - x86-64 Linux, System V ABI, AT&T syntax
# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# Computation:
#   1. Zero out y[0..n-1]
#   2. For each row i in 0..m-1:
#        tmp[i] = sum_j A[i][j] * x[j]
#        For each j in 0..n-1:
#            y[j] += A[i][j] * tmp[i]

    .text
    .globl atax
    .type atax, @function

atax:
    # Save callee-saved: rbp, rbx, r12-r15
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Assign:
    # r12 = m
    # r13 = n
    # r14 = A
    # r15 = x
    # rbx = y (base pointer, kept constant)
    # tmp  saved at -8(%rbp)
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8,  %rbx
    movq    %r9,  -8(%rbp)

    # --- Zero out y[0..n-1] ---
    # Use rax as loop counter, and a temp pointer
    movq    %rbx, %rax       # rax = pointer to y[i], starts at y
    movq    %r13, %rcx       # rcx = n (count)
    testq   %rcx, %rcx
    je      .Lzero_done
.Lzero_loop:
    xorpd   %xmm0, %xmm0
    movlpd  %xmm0, (%rax)
    addq    $8, %rax
    decq    %rcx
    jne     .Lzero_loop
.Lzero_done:
    # rbx still holds y base

    # --- Main loop: for i = 0 to m-1 ---
    # r12 = m, r14 = A, r15 = x, rbx = y, tmp at -8(%rbp)
    #
    # For each i:
    #   row_ptr = A + i*n
    #   tmp[i] = sum_j row_ptr[j] * x[j]
    #   y[j] += row_ptr[j] * tmp[i]

    # Outer loop: i from 0 to m-1
    testq   %r12, %r12
    je      .Ldone_outer

.Louter_loop:
    # r12 currently holds the remaining count? Let me use a separate counter.
    # Let me use: rdi = i (loop index), from 0 to m-1
    # I'll use rdi as the loop index.

    # Reset rdi to 0 for the outer loop. Actually, let me use a counter from m down to 1.
    # Let me reload m into a counter.

    # I'll restructure: use rdi = 0, loop while rdi < m.
    # But r12 = m. Let me use:
    #   rdi = 0
    #   while rdi < r12: do stuff, rdi++

    # Let me set up the outer loop properly.
    movq    $0, %rdi

.Louter_check:
    cmpq    %r12, %rdi
    jge     .Ldone_outer

    # --- Compute tmp[i] = sum_j A[i][j] * x[j] ---
    # row_ptr = A + i*n = r14 + rdi * r13
    movq    %r13, %rax
    imulq   %rdi, %rax
    addq    %r14, %rax       # rax = &A[i][0]

    # Inner loop over j: 0 to n-1
    xorpd   %xmm0, %xmm0     # xmm0 = 0.0 (accumulator for tmp[i])
    movq    $0, %rcx          # j = 0
    testq   %r13, %r13        # if n == 0, skip (but n >= 1)
    jle     .Linner_done

.Linner_loop:
    # A[i][j] at rax + j*8
    # x[j] at r15 + j*8
    movq    %rcx, %rax2       # Can't, rax is row_ptr. Let me use rax for row_ptr, and compute offset.
    # Let me use: row_ptr in rax, and use rcx as j index.
    # A[i][j] = *(rax + rcx*8)
    # x[j] = *(r15 + rcx*8)

    movq    %rcx, %rax2       # Not valid syntax. Let me use a different register.
    # I'll use: rax = row_ptr, and compute address with lea.

    # Let me redo: keep row_ptr in rax, use rcx as j.
    # But I need rax for row_ptr. Let me use lea.

    # Actually, let me just reload row_ptr each iteration or keep it and adjust.
    # Simpler: use two pointers that advance.

    # Let me restart the inner loop with pointer-based approach:
    # pA = &A[i][0] (in rax)
    # pX = &x[0] (in r15)
    # pA advances by 8, pX advances by 8, count = n

    # I already have rax = row_ptr. Let me use r15 as pX (it's x base).
    # Save pX since r15 is x base. I'll use r15 as a running pointer and restore later.
    # Actually, let me use a local pointer.

    # Let me use: rax = pA (running), and keep x_base in r15, use rcx as j,
    # compute x_addr = r15 + rcx*8.

    # For simplicity, I'll just compute addresses each time.
    # Since this is for correctness, not speed, scalar loops are fine.

    # Inner loop for tmp[i]:
    movq    $0, %rcx          # j = 0
    testq   %r13, %r13
    jle     .Linner_done

.Linner_loop2:
    # Compute A[i][j] address: rax + rcx*8
    # But rax is row_ptr. Let me keep row_ptr in a register.
    # I'll use: row_ptr is in rax (don't modify it).
    # A[i][j] = *(rax + rcx*8)
    # x[j] = *(r15 + rcx*8)

    # Load A[i][j]
    movq    %rcx, %r11
    salq    $3, %r11
    addq    %r14, %r11        # No, r14 is A base, not row_ptr.
    # Ugh, I keep confusing myself. Let me be very explicit.

    # r14 = A base
    # r13 = n
    # rdi = i (outer loop index)
    # rax = &A[i][0] = r14 + rdi*r13*8... no, r14 + rdi*r13 (in elements, times 8 for bytes)
    # Wait, A is double*, so element size is 8 bytes.
    # &A[i][0] = (char*)r14 + rdi * r13 * 8

    # Let me recompute: rax should = r14 + rdi * r13 * 8
    # I did: rax = r13 * rdi, then add r14. That's in elements, not bytes.
    # Bug! Need to multiply by 8.

    # Let me fix: row_ptr_bytes = r14 + (rdi * r13) * 8
    # Or equivalently: (r14/8 + rdi*r13) * 8, but simpler to just do pointer arithmetic.

    # Let me redo the row pointer computation:
    movq    %r13, %rax
    imulq   %rdi, %rax
    # rax = i * n (number of doubles)
    # Multiply by 8 for bytes:
    salq    $3, %rax
    addq    %r14, %rax       # rax = &A[i][0] (byte address)

    # Now inner loop:
    xorpd   %xmm0, %xmm0     # accumulator
    movq    $0, %rcx          # j = 0
    testq   %r13, %r13
    jle     .Linner_done

.Linner_loop:
    # pA = rax + rcx*8
    # pX = r15 + rcx*8
    # Load A[i][j]
    movq    %rcx, %r11
    salq    $3, %r11
    addq    %rax, %r11        # r11 = &A[i][j]
    movlpd  (%r11), %xmm1     # xmm1 = A[i][j]

    # Load x[j]
    movq    %rcx, %r11
    salq    $3, %r11
    addq    %r15, %r11        # r11 = &x[j]
    movlpd  (%r11), %xmm2     # xmm2 = x[j]

    # Multiply
    mulpd   %xmm2, %xmm1      # xmm1 = A[i][j] * x[j]
    addpd   %xmm1, %xmm0      # accumulator += product

    incq    %rcx
    cmpq    %r13, %rcx
    jne     .Linner_loop

.Linner_done:
    # Save tmp[i] = xmm0
    # tmp is at -8(%rbp), tmp[i] = tmp + i*8
    movq    %rdi, %r11
    salq    $3, %r11
    addq    $-8(%rbp), %r11   # r11 = &tmp[i]
    movlpd  %xmm0, (%r11)     # tmp[i] = accumulator

    # --- Update y: y[j] += A[i][j] * tmp[i] ---
    # tmp[i] is in xmm0 (still have it)
    # For j = 0 to n-1:
    #   y[j] += A[i][j] * tmp[i]

    movq    $0, %rcx          # j = 0
    testq   %r13, %r13
    jle     .Ly_done

    # rax still holds &A[i][0]
    # rbx holds y base

.Ly_loop:
    # A[i][j] = *(rax + rcx*8)
    # y[j] = *(rbx + rcx*8)
    movq    %rcx, %r11
    salq    $3, %r11
    addq    %rax, %r11        # &A[i][j]
    movlpd  (%r11), %xmm1     # A[i][j]

    # xmm0 = tmp[i]
    mulpd   %xmm0, %xmm1      # xmm1 = A[i][j] * tmp[i]

    # y[j] += xmm1
    movq    %rcx, %r11
    salq    $3, %r11
    addq    %rbx, %r11        # &y[j]
    movlpd  (%r11), %xmm2     # old y[j]
    addpd   %xmm1, %xmm2      # y[j] + A[i][j]*tmp[i]
    movlpd  %xmm2, (%r11)     # store back

    incq    %rcx
    cmpq    %r13, %rcx
    jne     .Ly_loop

.Ly_done:
    # End of inner processing for this i
    incq    %rdi
    jmp     .Louter_check

.Ldone_outer:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size atax, .-atax
