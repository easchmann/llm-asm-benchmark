    .globl jacobi2d
    .type jacobi2d, @function

    .text

jacobi2d:
    push    %rbp
    push    %r15
    push    %r14
    push    %r13
    push    %r12
    push    %rbx
    push    %r11
    push    %r10
    push    %r9
    push    %r8

    mov     %rdi, %r15      # r15 = tsteps
    mov     %rsi, %r14      # r14 = n
    mov     %rdx, %r13      # r13 = A
    mov     %rcx, %r12      # r12 = B

    test    %r15, %r15
    jle     .Ldone

    lea     -2(%r14), %r11  # r11 = n-2 = max interior index

    # Preload constant 0.2 into xmm0 once
    movsd   .Lconst_0_2(%rip), %xmm0

.Louter:
    # Phase 1: compute B from A
    # src = A (r13), dst = B (r12)
    mov     $1, %r10        # r10 = i, interior row index
.Lp1_row:
    cmp     %r11, %r10
    jg      .Lp1_done

    # Compute row offsets
    mov     %r14, %rax
    imul    %r10, %rax, %rax    # rax = i*n
    shl     $3, %rax            # rax = i*n*8
    lea     (%rax, %r13), %rbx  # rbx = &A[i*n]
    lea     (%rax, %r12), %r8   # r8 = &B[i*n]

    # Precompute n*8 for vertical offsets
    mov     %r14, %rax
    shl     $3, %rax            # rax = n*8
    mov     %rax, %rcx          # Save n*8 in rcx

    mov     $1, %r9             # r9 = j, interior col index
.Lp1_col:
    cmp     %r11, %r9
    jg      .Lp1_next_row

    # Compute j*8
    mov     %r9, %rax
    shl     $3, %rax            # rax = j*8
    lea     (%rax, %rbx), %r10  # r10 = &A[i,j]
    lea     (%rax, %r8), %r11   # r11 = &B[i,j]

    # Load 5 values from A
    movsd   (%r10), %xmm1       # xmm1 = A[i,j]
    movsd   -8(%r10), %xmm2     # xmm2 = A[i,j-1]
    movsd   8(%r10), %xmm3      # xmm3 = A[i,j+1]

    # A[i-1,j] = &A[i,j] - n*8
    sub     %rcx, %r10          # r10 = &A[i-1,j]
    movsd   (%r10), %xmm4       # xmm4 = A[i-1,j]
    add     %rcx, %r10          # restore r10 = &A[i,j]

    # A[i+1,j] = &A[i,j] + n*8
    add     %rcx, %r10          # r10 = &A[i+1,j]
    movsd   (%r10), %xmm5       # xmm5 = A[i+1,j]
    sub     %rcx, %r10          # restore r10 = &A[i,j]

    # Sum them
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1

    # Multiply by 0.2
    mulsd   %xmm0, %xmm1

    # Store to B[i,j]
    movsd   %xmm1, (%r11)

    inc     %r9
    jmp     .Lp1_col

.Lp1_next_row:
    inc     %r10
    jmp     .Lp1_row

.Lp1_done:
    # Phase 2: compute A from B
    # src = B (r12), dst = A (r13)
    mov     $1, %r10
.Lp2_row:
    cmp     %r11, %r10
    jg      .Louter_next

    mov     %r14, %rax
    imul    %r10, %rax, %rax
    shl     $3, %rax
    lea     (%rax, %r12), %rbx  # rbx = &B[i*n] (source)
    lea     (%rax, %r13), %r8   # r8 = &A[i*n] (destination)

    # Precompute n*8 for vertical offsets
    mov     %r14, %rax
    shl     $3, %rax            # rax = n*8
    mov     %rax, %rcx          # Save n*8 in rcx

    mov     $1, %r9             # r9 = j, interior col index
.Lp2_col:
    cmp     %r11, %r9
    jg      .Lp2_next_row

    # Compute j*8
    mov     %r9, %rax
    shl     $3, %rax            # rax = j*8
    lea     (%rax, %rbx), %r10  # r10 = &B[i,j] (center of B, source)
    lea     (%rax, %r8), %r11   # r11 = &A[i,j] (center of A, destination)

    # Load 5 values from B
    movsd   (%r10), %xmm1       # xmm1 = B[i,j]
    movsd   -8(%r10), %xmm2     # xmm2 = B[i,j-1]
    movsd   8(%r10), %xmm3      # xmm3 = B[i,j+1]

    # B[i-1,j] = &B[i,j] - n*8
    sub     %rcx, %r10          # r10 = &B[i-1,j]
    movsd   (%r10), %xmm4       # xmm4 = B[i-1,j]
    add     %rcx, %r10          # restore r10 = &B[i,j]

    # B[i+1,j] = &B[i,j] + n*8
    add     %rcx, %r10          # r10 = &B[i+1,j]
    movsd   (%r10), %xmm5       # xmm5 = B[i+1,j]
    sub     %rcx, %r10          # restore r10 = &B[i,j]

    # Sum them
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1

    # Multiply by 0.2
    mulsd   %xmm0, %xmm1

    # Store to A[i,j]
    movsd   %xmm1, (%r11)

    inc     %r9
    jmp     .Lp2_col

.Lp2_next_row:
    inc     %r10
    jmp     .Lp2_row

.Louter_next:
    dec     %r15
    jle     .Ldone
    jmp     .Louter

.Ldone:
    pop     %r8
    pop     %r9
    pop     %r10
    pop     %r11
    pop     %rbx
    pop     %r12
    pop     %r13
    pop     %r14
    pop     %r15
    pop     %rbp
    ret

    .align 8
    .Lconst_0_2:
    .double 0.2

    .size jacobi2d, .-jacobi2d
