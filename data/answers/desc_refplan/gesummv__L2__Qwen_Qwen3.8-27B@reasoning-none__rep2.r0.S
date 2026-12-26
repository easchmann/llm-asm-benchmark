    .globl gesummv
    .text

gesummv:
    push    rbp
    mov     rbp, rsp
    push    r12
    push    r13
    push    r14
    push    r15
    push    rbx

    mov     r12, rdi          # n
    mov     r13, rsi          # A
    mov     r14, rdx          # B
    mov     r15, rcx          # tmp
    mov     rbx, r8           # x
    mov     r10, r9           # y (output)

    # alpha in xmm0, beta in xmm1
    # Keep these in xmm0/xmm1, but we'll also need them later.
    # Let's save them to ymm registers or use them directly.
    # Actually, let's just use them. We'll need alpha and beta for each row.
    # We can keep them in xmm0 and xmm1, but we need to be careful not to clobber them.
    # Let's use ymm0 for alpha broadcast, ymm1 for beta broadcast.

    # Check if n == 0
    test    r12, r12
    jz      .Lexit

    # Precompute 4*n for potential use, and n & -4
    # We'll use the approach: process 4 at a time, then handle remainder

    # Save alpha and beta
    movupd  ymm0, xmm0        # alpha (broadcast to 4 lanes)
    movupd  ymm1, xmm1        # beta (broadcast to 4 lanes)

    # Outer loop: for i = 0 to n-1
    xor     rax, rax          # row index i

.Lrow_loop:
    cmp     rax, r12
    jge     .Lexit

    # For row i:
    # sum_A = sum_j A[i][j] * x[j]
    # sum_B = sum_j B[i][j] * x[j]
    # y[i] = alpha * sum_A + beta * sum_B
    # tmp[i] = sum_A  (or whatever, since tmp is scratch)

    # Pointers for current row
    # A_row = A + i*n
    # B_row = B + i*n
    mov     rcx, r12          # n
    imul    rcx, rax          # rcx = i * n
    lea     rdx, [r13 + rcx*8]   # rdx = A + i*n*8 (start of row i)
    lea     r11, [r14 + rcx*8]   # r11 = B + i*n*8 (start of row i)

    # Vectorized dot product for A row
    # We'll accumulate in ymm2 (for A) and ymm3 (for B)
    xorps   ymm2, ymm2        # acc_A
    xorps   ymm3, ymm3        # acc_B

    # Process in chunks of 4
    mov     rcx, r12          # n
    # Number of full groups of 4
    shr     rcx, 2            # rcx = n / 4

    # j index for x
    mov     rsi, rbx          # x pointer
    lea     rdi, [rdx]        # A row pointer
    lea     r8, [r11]         # B row pointer

.Lvec_inner:
    test    rcx, rcx
    jz      .Lvec_done

    # Load x[4]
    vmovupd ymm4, [rsi]       # x[j..j+3]
    add     rsi, 32           # x += 4

    # A row
    vmovupd ymm5, [rdi]       # A_row[j..j+3]
    add     rdi, 32

    # B row
    vmovupd ymm6, [r8]        # B_row[j..j+3]
    add     r8, 32

    # Multiply and accumulate
    vmulpd  ymm5, ymm4
    vaddpd  ymm2, ymm2, ymm5  # acc_A += A * x

    vmulpd  ymm6, ymm4
    vaddpd  ymm3, ymm3, ymm6  # acc_B += B * x

    dec     rcx
    jmp     .Lvec_inner

.Lvec_done:
    # Now handle remaining n % 4 elements
    mov     rcx, r12
    and     rcx, 3            # rcx = n % 4

.Lscalar_inner:
    test    rcx, rcx
    jz      .Lcompute

    # Load x scalar
    vmovsd  xmm4, [rsi]
    add     rsi, 8

    # A scalar
    vmovsd  xmm5, [rdi]
    add     rdi, 8

    # B scalar
    vmovsd  xmm6, [r8]
    add     r8, 8

    # Multiply
    vmulsd  xmm5, xmm4
    vmulsd  xmm6, xmm4

    # Accumulate into lower double of ymm2 and ymm3
    # We need to add to the first element only
    # Insert into ymm2[0]
    vinsertf128 ymm7, ymm2, 0, 0
    # Actually, let's just extract and add, or use a different approach
    # Let's use: add to element 0
    # vextractf128 xmm7, ymm2, 0  # lower half
    # But simpler: since we only care about the sum, let's do horizontal add at the end
    # For now, let's accumulate the scalar part separately
    # Actually, let me restructure: accumulate scalars in separate variables

    # Let me redo this more carefully.
    # The vector part gives us 4 separate sums that need horizontal addition.
    # The scalar part adds to the total.
    # Let's handle the scalar remainder by adding to the first lane of the accumulator.

    # Extract lower half of acc_A
    vextractf128 xmm7, ymm2, 0
    addsd   xmm7, xmm5
    # Insert back
    vinsertf128 ymm2, ymm2, xmm7, 0

    vextractf128 xmm7, ymm3, 0
    addsd   xmm7, xmm6
    vinsertf128 ymm3, ymm3, xmm7, 0

    dec     rcx
    jmp     .Lscalar_inner

.Lcompute:
    # Horizontal sum of ymm2 (4 doubles -> 1)
    # ymm2 has 4 partial sums
    # Add upper half to lower half
    vextractf128 xmm4, ymm2, 1   # upper
    vextractf128 xmm5, ymm2, 0   # lower
    addpd   xmm4, xmm5           # now xmm4 has [sum_low, sum_high] where each is sum of 2

    # Add the two
    vextractf128 xmm5, xmm4, 1
    addsd   xmm4, xmm5           # xmm4 = total sum for A

    # Same for ymm3
    vextractf128 xmm5, ymm3, 1
    vextractf128 xmm6, ymm3, 0
    addpd   xmm5, xmm6
    vextractf128 xmm6, xmm5, 1
    addsd   xmm5, xmm6           # xmm5 = total sum for B

    # y[i] = alpha * sum_A + beta * sum_B
    vmulsd  xmm6, xmm0           # alpha * sum_A  (xmm0 has alpha in low)
    vmulsd  xmm7, xmm1           # beta * sum_B
    addsd   xmm6, xmm7           # total

    # Store y[i]
    mov     rcx, rax
    lea     rdx, [r10 + rcx*8]
    movsd   [rdx], xmm6

    # Store tmp[i] = sum_A (scratch, but let's store it)
    mov     rcx, rax
    lea     rdx, [r15 + rcx*8]
    movsd   [rdx], xmm4

    # Next row
    inc     rax
    jmp     .Lrow_loop

.Lexit:
    vzeroupper
    pop     rbx
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    ret
