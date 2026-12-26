    .text
    .globl atax
    .type atax, @function

atax:
    # atax(m, n, A, x, y, tmp)
    # Compute y = A^T * (A * x)
    #
    # System V calling convention:
    #   m   = rdi
    #   n   = rsi
    #   A   = rdx
    #   x   = rcx
    #   y   = r8
    #   tmp = r9
    #
    # Implementation:
    # Phase 1: tmp = A * x
    # Phase 2: y = A^T * tmp

    # Save A base to r12 (callee-saved, must restore)
    push    r12
    mov     r12, rdx          # r12 = A base

    # Save m and n to r10, r11 (caller-saved, safe to use)
    mov     r10, rdi          # r10 = m
    mov     r11, rsi          # r11 = n

    # Phase 1: tmp[i] = sum_j A[i*n+j] * x[j]
    # Use rdx as running row pointer (starts at A, advances by n*8 each row)
    # Use rcx as x pointer (base, doesn't advance)
    # Use rdi as row index i (0 to m-1)
    # Use rsi as column index j (0 to n-1)

    test    r10, r10
    jle     .Lphase2

    mov     rdx, r12          # rdx = current row pointer (starts at A)
    mov     r9, r9            # r9 = tmp base (already set)

    xor     rdi, rdi          # i = 0

.Lrow_loop:
    # Compute dot product for row i
    vxorpd  xmm0, xmm0, xmm0  # sum = 0
    xor     rsi, rsi          # j = 0

.Ldot_inner:
    # Load A[i*n + j] and x[j]
    # A[i*n+j] is at rdx + j*8
    # x[j] is at rcx + j*8
    lea     rax, [rdx + rsi*8]   # rax = &A[i*n+j]
    lea     rbx, [rcx + rsi*8]   # rbx = &x[j]

    vmovsd  xmm1, (rax)        # xmm1 = A[i*n+j]
    vmovsd  xmm2, (rbx)        # xmm2 = x[j]
    vmulsd  xmm1, xmm1, xmm2   # xmm1 = A[i*n+j] * x[j]
    vaddsd  xmm0, xmm0, xmm1   # sum += A[i*n+j] * x[j]

    inc     rsi
    cmp     rsi, r11
    jb      .Ldot_inner

    # Store sum to tmp[i]
    lea     rax, [r9 + rdi*8]  # rax = &tmp[i]
    vmovsd  (rax), xmm0

    # Advance row pointer: rdx += n * 8
    mov     rax, r11
    shl     rax, 3
    add     rdx, rax

    inc     rdi
    cmp     rdi, r10
    jb      .Lrow_loop

.Lphase2:
    # Phase 2: y[j] = sum_i A[i*n+j] * tmp[i]
    # We need to iterate over columns j, and for each column, accumulate
    # A[i*n+j] * tmp[i] over all rows i.
    # 
    # Since A is stored row-major, accessing A[i*n+j] for fixed j and varying i
    # means jumping by n*8 bytes each time.
    #
    # Use rsi as column index j (0 to n-1)
    # Use rdi as row index i (0 to m-1)
    # Use r8 as y base, r9 as tmp base, r12 as A base

    test    r11, r11
    jle     .Lcleanup

    xor     rsi, rsi          # j = 0

.Lcol_loop:
    # Compute y[j] = sum_i A[i*n+j] * tmp[i]
    vxorpd  xmm0, xmm0, xmm0  # sum = 0
    xor     rdi, rdi          # i = 0
    mov     rdx, r12          # rdx = A base (for computing A[i*n+j])

.Ltranspose_inner:
    # A[i*n+j] is at r12 + (i*n + j) * 8
    # tmp[i] is at r9 + i*8
    #
    # Compute offset for A[i*n+j]: (i*n + j) * 8
    mov     rax, rdi
    mul     rax, r11          # rax = i * n
    add     rax, rsi          # rax = i*n + j
    shl     rax, 3            # rax = (i*n+j) * 8
    lea     rbx, [r12 + rax]  # rbx = &A[i*n+j]

    # Load A[i*n+j] and tmp[i]
    lea     rcx, [r9 + rdi*8] # rcx = &tmp[i]
    vmovsd  xmm1, (rbx)       # xmm1 = A[i*n+j]
    vmovsd  xmm2, (rcx)       # xmm2 = tmp[i]
    vmulsd  xmm1, xmm1, xmm2  # xmm1 = A[i*n+j] * tmp[i]
    vaddsd  xmm0, xmm0, xmm1  # sum += A[i*n+j] * tmp[i]

    inc     rdi
    cmp     rdi, r10
    jb      .Ltranspose_inner

    # Store sum to y[j]
    lea     rax, [r8 + rsi*8] # rax = &y[j]
    vmovsd  (rax), xmm0

    inc     rsi
    cmp     rsi, r11
    jb      .Lcol_loop

.Lcleanup:
    pop     r12
    vzeroupper
    ret

    .section .note.GNU-stack, "", @progbits
