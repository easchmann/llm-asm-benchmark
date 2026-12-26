    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    # void jacobi2d(long tsteps, long n, double *A, double *B)
    # System V AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B
    # Callee-saved registers we use: r12, r13, r14, r15, rbx, rbp

    push    %rbp
    push    %r15
    push    %r14
    push    %r13
    push    %r12
    push    %rbx
    mov     %rsp, %rbp
    sub     $16, %rsp

    # Save arguments to callee-saved registers
    mov     %rdi, %r12       # r12 = tsteps
    mov     %rsi, %r13       # r13 = n
    mov     %rdx, %r14       # r14 = A
    mov     %rcx, %r15       # r15 = B

    # Compute n*8 (byte stride per row)
    mov     %r13, %rbx
    sal     $3, %rbx          # rbx = n * 8

    # Load 0.2 into xmm5
    # 0.2 in double precision = 0x3FCC000000000000
    movabs  $0x3FCC000000000000, %rax
    movq    %rax, -8(%rbp)
    movsd   -8(%rbp), %xmm5

    # n-2: the last interior index
    lea     -2(%r13), %r11    # r11 = n - 2

    # Loop over tsteps
    .Lloop_tsteps:
    # -------------------------------------------------------
    # Step 1: B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])
    # for i = 1..n-2, j = 1..n-2
    # -------------------------------------------------------
    # Precompute base offsets
    # For row i, base address in A: &A[i][0] = A + i*n*8
    # We iterate i from 1 to n-2

    lea     1(%r13), %r10     # will use as i, start at 1
    # Actually let's use r10 as i

    mov     $1, %r10          # i = 1

    .Ls1_i:
    # Check if i <= n-2
    cmp     %r10, %r11
    jg      .Ls1_done

    # Compute row offset for i in bytes
    mov     %r10, %rax
    sal     $3, %rax
    mul     %r13              # rax = i * n * 8  (i << 3) * n
    lea     (%r14, %rax), %r8   # r8 = &A[i][0]
    lea     (%r15, %rax), %r9   # r9 = &B[i][0]

    # j from 1 to n-2
    mov     $1, %rcx          # rcx = j

    .Ls1_j:
    cmp     %rcx, %r11
    jg      .Ls1_next_i

    # &A[i][j] = r8 + j*8
    lea     (%r8, %rcx, 8), %rdx  # rdx = &A[i][j]
    # &A[i-1][j] = rdx - rbx
    sub     %rdx, %rax
    # Actually let me recompute more carefully
    # rdx currently = &A[i][j]
    # We need:
    # A[i][j]   = [rdx]
    # A[i-1][j] = [rdx - rbx]
    # A[i+1][j] = [rdx + rbx]
    # A[i][j-1] = [rdx - 8]
    # A[i][j+1] = [rdx + 8]

    movsd   (%rdx), %xmm0            # A[i][j]
    mov     %rdx, %rax
    sub     %rbx, %rax
    movsd   (%rax), %xmm1            # A[i-1][j]
    mov     %rdx, %rax
    add     %rbx, %rax
    movsd   (%rax), %xmm2            # A[i+1][j]
    lea     -8(%rdx), %rax
    movsd   (%rax), %xmm3            # A[i][j-1]
    lea     8(%rdx), %rax
    movsd   (%rax), %xmm4            # A[i][j+1]

    # Sum all 5 values
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    mulsd   %xmm5, %xmm0

    # Store to B[i][j] = r9 + j*8
    lea     (%r9, %rcx, 8), %rax
    movsd   %xmm0, (%rax)

    inc     %rcx
    jmp     .Ls1_j

    .Ls1_next_i:
    inc     %r10
    jmp     .Ls1_i

    .Ls1_done:
    # -------------------------------------------------------
    # Step 2: A[i][j] = 0.2 * (B[i][j] + B[i-1][j] + B[i+1][j] + B[i][j-1] + B[i][j+1])
    # for i = 1..n-2, j = 1..n-2
    # -------------------------------------------------------
    mov     $1, %r10          # i = 1

    .Ls2_i:
    cmp     %r10, %r11
    jg      .Ls2_done

    # Compute row offset for i in bytes
    mov     %r10, %rax
    sal     $3, %rax
    mul     %r13              # rax = i * n * 8
    lea     (%r15, %rax), %r8   # r8 = &B[i][0]
    lea     (%r14, %rax), %r9   # r9 = &A[i][0]

    mov     $1, %rcx          # rcx = j

    .Ls2_j:
    cmp     %rcx, %r11
    jg      .Ls2_next_i

    # &B[i][j] = r8 + j*8
    lea     (%r8, %rcx, 8), %rdx  # rdx = &B[i][j]

    movsd   (%rdx), %xmm0            # B[i][j]
    mov     %rdx, %rax
    sub     %rbx, %rax
    movsd   (%rax), %xmm1            # B[i-1][j]
    mov     %rdx, %rax
    add     %rbx, %rax
    movsd   (%rax), %xmm2            # B[i+1][j]
    lea     -8(%rdx), %rax
    movsd   (%rax), %xmm3            # B[i][j-1]
    lea     8(%rdx), %rax
    movsd   (%rax), %xmm4            # B[i][j+1]

    # Sum all 5 values
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    mulsd   %xmm5, %xmm0

    # Store to A[i][j] = r9 + j*8
    lea     (%r9, %rcx, 8), %rax
    movsd   %xmm0, (%rax)

    inc     %rcx
    jmp     .Ls2_j

    .Ls2_next_i:
    inc     %r10
    jmp     .Ls2_i

    .Ls2_done:
    # Decrement tsteps
    dec     %r12
    jnz     .Lloop_tsteps

    # Epilogue
    add     $16, %rsp
    pop     %rbx
    pop     %r12
    pop     %r13
    pop     %r14
    pop     %r15
    pop     %rbp
    ret

    .size jacobi2d, .-jacobi2d
