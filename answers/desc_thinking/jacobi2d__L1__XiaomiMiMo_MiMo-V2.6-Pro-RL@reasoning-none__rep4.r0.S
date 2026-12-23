    .text
    .globl jacobi2d
    .type  jacobi2d, @function
jacobi2d:
    # System V calling convention:
    #   rdi = tsteps
    #   rsi = n
    #   rdx = A
    #   rcx = B
    #
    # Register allocation:
    #   rdi = tsteps (counter)
    #   rsi = n
    #   rdx = A
    #   rcx = B
    #   r8  = n (row stride in bytes) = n * 8
    #   r9  = interior row count = n - 2
    #   r10 = interior column limit (index) = n - 2
    #   rax = inner count for vector loop (scalar tail handled separately)
    #
    # We compute the two sweeps per timestep:
    #   sweep A -> B, then sweep B -> A

    test  rdi, rdi
    jle   .Ldone
    cmp   rsi, 3
    jl    .Ldone

    mov   r8, rsi
    shl   r8, 3          # r8 = n * 8 (row byte stride)

    lea   r9, [rsi-2]    # r9 = n - 2 (number of interior rows)
    lea   r10, [rsi-2]   # r10 = n - 2 (last valid interior column index)

    .p2align 4
.Ltsteps:
    # ---------------------------------------------------------------
    # Sweep 1: B <- 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    # ---------------------------------------------------------------
    xor   r11, r11       # r11 = i counter (0..r9-1), row index i = r11 + 1
.LrowB:
    # row pointers:
    #   A[i-1][*] -> rsi_row = rdx + (i-1)*r8 = rdx + r11*r8
    #   A[i][*]   -> rsi_row + r8
    #   A[i+1][*] -> rsi_row + 2*r8

    lea   r12, [rdx + r11*8]
    imul  r12, r11, r8
    add   r12, rdx       # r12 = &A[i-1][0] = A + (i-1)*r8, i-1 = r11

    lea   r13, [r12 + r8]     # r13 = &A[i][0]
    lea   r14, [r12 + r8*2]   # r14 = &A[i+1][0]

    # Output row: B[i][0] = rcx_out
    lea   r15, [rcx + r13]
    sub   r15, rdx            # B[i] base = B + i*r8
    # Simpler recompute: r15 = rcx + (r11+1)*r8
    lea   r15, [rcx + r11*8]
    imul  r15, r11, r8
    add   r15, rcx
    add   r15, r8             # B[i] = B + (r11+1)*r8

    # j from 1 to n-2
    mov   rax, 1              # rax = j
.LcolB:
    # Load 5 doubles:
    #   A[i][j-1], A[i][j], A[i][j+1], A[i-1][j], A[i+1][j]
    # Compute sum and multiply by 0.2
    # Store to B[i][j]

    # Offset of column j in byte: j*8
    lea   rbp, [rax*8]

    # A[i-1][j] = r12 + rbp
    # A[i][j-1] = r13 + rbp - 8
    # A[i][j]   = r13 + rbp
    # A[i][j+1] = r13 + rbp + 8
    # A[i+1][j] = r14 + rbp

    movsd xmm0, [r13 + rbp]        # A[i][j]
    addsd xmm0, [r13 + rbp - 8]    # + A[i][j-1]
    addsd xmm0, [r13 + rbp + 8]    # + A[i][j+1]
    addsd xmm0, [r14 + rbp]        # + A[i+1][j]
    addsd xmm0, [r12 + rbp]        # + A[i-1][j]
    mulsd xmm0, [.LCfive]          # * 0.2
    movsd [r15 + rbp], xmm0        # B[i][j] = ...

    inc   rax
    cmp   rax, r10
    jle   .LcolB

    inc   r11
    cmp   r11, r9
    jl    .LrowB

    # ---------------------------------------------------------------
    # Sweep 2: A <- 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    # ---------------------------------------------------------------
    xor   r11, r11       # i counter
.LrowA:
    lea   r12, [rcx + r11*8]
    imul  r12, r11, r8
    add   r12, rcx       # B + r11*r8

    lea   r13, [r12 + r8]     # &B[i][0]
    lea   r14, [r12 + r8*2]   # &B[i+1][0]

    lea   r15, [rdx + r11*8]
    imul  r15, r11, r8
    add   r15, rdx
    add   r15, r8             # A[i] = A + (r11+1)*r8

    mov   rax, 1              # j
.LcolA:
    lea   rbp, [rax*8]

    movsd xmm0, [r13 + rbp]        # B[i][j]
    addsd xmm0, [r13 + rbp - 8]    # + B[i][j-1]
    addsd xmm0, [r13 + rbp + 8]    # + B[i][j+1]
    addsd xmm0, [r14 + rbp]        # + B[i+1][j]
    addsd xmm0, [r12 + rbp]        # + B[i-1][j]
    mulsd xmm0, [.LCfive]
    movsd [r15 + rbp], xmm0        # A[i][j] = ...

    inc   rax
    cmp   rax, r10
    jle   .LcolA

    inc   r11
    cmp   r11, r9
    jl    .LrowA

    dec   rdi
    jg    .Ltsteps

.Ldone:
    ret

    .section .rodata
    .align 8
.LCfive:
    .double 0.2
