.text
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    # System V calling convention:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    movq    %rdi, %r11      # save tsteps in r11
    movq    %rsi, %r12      # save n in r12
    movq    %rdx, %r13      # save A in r13
    movq    %rcx, %r14      # save B in r14

    # If tsteps <= 0, return immediately
    cmpq    $0, %r11
    jle     .Ldone

    # r15 = A, rbx = B (the two working pointers)
    # We alternate: first step A->B, then B->A, etc.

    movq    %r13, %r15      # r15 points to current source
    movq    %r14, %rbx      # rbx points to current destination

.Louter_loop:
    # r15 = src, rbx = dst
    # For each interior row i (1 to n-2), compute new interior columns

    movq    %r12, %rcx      # rcx = i (row counter), starting at 1
    cmpq    %r12, %rcx
    jge     .Lswap_and_decr  # no interior rows if n < 3 (but n >= 3 guaranteed)

    # Compute interior row
    # src row i is at src + i*n*8
    # dst row i is at dst + i*n*8
    # We need to write to dst[i*n + j] for j = 1..n-2
    # Value = 0.2 * (src[i*n+j] + src[i*n+j-1] + src[i*n+j+1] + src[(i-1)*n+j] + src[(i+1)*n+j])

.Lrow_loop:
    # Current row index in rcx
    # Load pointers:
    #   curr_row = r15 + rcx * n * 8
    #   prev_row = r15 + (rcx-1) * n * 8
    #   next_row = r15 + (rcx+1) * n * 8
    #   dst_row  = rbx + rcx * n * 8

    # Compute offsets
    movq    %rcx, %rax
    imulq   %r12, %rax      # rax = rcx * n (in elements)
    leaq    (%r15, %rax, 8), %r8   # r8 = curr_row (as element ptr, but we'll use byte offsets)
    # Actually let's work with byte offsets.
    # rax = rcx * n (element count), multiply by 8 for bytes
    imulq   $8, %rax
    leaq    (%r15, %rax), %r8      # r8 = &src[i][0]
    leaq    -8(%r8), %r9           # r9 = &src[i-1][0] (subtract one row: n*8 bytes... wait)
    # Actually prev_row = src + (rcx-1)*n*8 = src + rcx*n*8 - n*8
    # So prev_row = r8 - n*8
    movq    %r12, %rax
    imulq   $8, %rax
    leaq    -(%rax)(%r8), %r9      # r9 = prev_row
    # next_row = r8 + n*8
    movq    %r12, %rax
    imulq   $8, %rax
    leaq    (%r8, %rax), %r10      # r10 = next_row

    # dst_row
    movq    %rcx, %rax
    imulq   %r12, %rax
    imulq   $8, %rax
    leaq    (%rbx, %rax), %r11_tmp # Can't use r11 (tsteps). Use another register.

    # Let me use different registers. Let me reconsider.
    # We have r12=n, r13=A, r14=B, r11=tsteps (saved), r15=src, rbx=dst
    # Available: rax, rcx (row), rdx, rsi, r8, r9, r10, r11 is tsteps...
    # Let me save tsteps differently.

    # Actually, I'll restructure. Let me use r11 for tsteps and be careful.
    # For dst_row, I can compute it into a temporary.

    # Let me redo this more carefully with register allocation:
    # r11 = tsteps (loop counter for outer)
    # r12 = n
    # r13 = A
    # r14 = B
    # r15 = src
    # rbx  = dst
    # rcx  = current row i
    # rax  = temp
    # rdx  = temp
    # rsi  = temp
    # r8   = curr_row pointer
    # r9   = prev_row pointer
    # r10  = next_row pointer
    # rdi  = temp (inner loop counter for columns)

    # We already computed r8, r9, r10. Now compute dst_row into rdi or another reg.
    # Let's use rsi for dst_row.

    movq    %rcx, %rax
    imulq   %r12, %rax
    imulq   $8, %rax
    leaq    (%rbx, %rax), %rsi     # rsi = dst_row

    # Now iterate over interior columns j = 1 to n-2
    movq    $1, %rdi               # rdi = j
    cmpq    %r12, %rdi             # compare with n
    # We need j < n-1, i.e., j <= n-2, i.e., j < n-1
    # Let's loop while rdi < n-1
    leaq    -1(%r12), %rax
    movq    %rax, %rax             # rax = n-1 (but we already used rax)
    # Hmm, let me just use a different approach.

    # j goes from 1 to n-2 inclusive. That's (n-2) elements if n>=3.
    # Loop while j < n-1
.Lcol_loop:
    # j is in rdi
    # Compute element offsets (in bytes) for column j
    # col_offset = j * 8
    movq    %rdi, %rax
    imulq   $8, %rax               # rax = j * 8

    # Load the 5 values
    movsd   0(%r8, %rax), %xmm0    # src[i][j]
    movsd   -8(%r8, %rax), %xmm1   # src[i][j-1] (left)
    movsd   8(%r8, %rax), %xmm2    # src[i][j+1] (right)
    movsd   0(%r9, %rax), %xmm3    # src[i-1][j] (up)
    movsd   0(%r10, %rax), %xmm4   # src[i+1][j] (down)

    # Sum them: xmm0 + xmm1 + xmm2 + xmm3 + xmm4
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    # 0.2 in double = 0x3FC999999999999A
    # Let's load it. We can put it in a static const.
    # Actually, let me define a const at the end.
    # For now, let me use a movsd from a constant.
    # Define: .LC0 = double 0.2

    # I'll add a constant section. Let me restructure to use a constant.
    # Actually, I can compute 0.2 as a constant in the code using a movapd or similar.
    # Let me just use a .quad for the constant.

    # I'll define .LC0 near the end. For now, let me assume it's at .LC0.

    # Load 0.2 into xmm5
    movsd   .LC0, %xmm5
    mulsd   %xmm5, %xmm0

    # Store to dst[i][j]
    movsd   %xmm0, 0(%rsi, %rax)

    # Increment j
    incq    %rdi
    # Check if j < n-1
    movq    %r12, %rax
    decq    %rax                   # rax = n-1
    cmpq    %rax, %rdi
    jl      .Lcol_loop

    # Next row
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lrow_loop

.Lswap_and_decr:
    # Swap src and dst
    movq    %r15, %rax
    movq    %rbx, %r15
    movq    %rax, %rbx

    # Decrement tsteps
    decq    %r11
    jg      .Louter_loop

.Ldone:
    ret

# Constant: 0.2 as double
.align 8
.LC0:
    .double 0.2

.size jacobi2d, .-jacobi2d
