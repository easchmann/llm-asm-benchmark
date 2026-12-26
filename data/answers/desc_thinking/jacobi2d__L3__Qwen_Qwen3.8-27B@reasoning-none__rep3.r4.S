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
    sub     $32, %rsp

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

    # Loop over tsteps
    .Lloop_tsteps:
    # -------------------------------------------------------
    # Step 1: B[i][j] = 0.2 * (A[i][j] + A[i-1][j] + A[i+1][j] + A[i][j-1] + A[i][j+1])
    # for i = 1..n-2, j = 1..n-2
    # -------------------------------------------------------
    mov     $1, %r10          # i = 1

    .Ls1_i:
    # Check if i < n-1 (i.e., i <= n-2)
    mov     %r13, %rax
    dec     %rax              # rax = n-1
    cmp     %r10, %rax
    jge     .Ls1_done

    mov     $1, %r9           # j = 1

    .Ls1_j:
    # Check if j < n-1 (i.e., j <= n-2)
    mov     %r13, %rax
    dec     %rax              # rax = n-1
    cmp     %r9, %rax
    jge     .Ls1_next_i

    # Compute byte offset: (i*n + j) * 8
    mov     %r10, %rax
    mul     %r13              # rax = i * n
    add     %r9, %rax         # rax = i*n + j
    sal     $3, %rax          # rax = (i*n + j) * 8

    # Compute address of A[i][j]
    lea     (%r14, %rax), %rax   # rax = &A[i][j]

    # Load the 5 values from A
    movsd   (%rax), %xmm0           # A[i][j]
    
    # &A[(i-1)*n + j] = rax - rbx
    mov     %rax, %rcx
    sub     %rbx, %rcx
    movsd   (%rcx), %xmm1           # A[i-1][j]
    
    # &A[(i+1)*n + j] = rax + rbx
    mov     %rax, %rcx
    add     %rbx, %rcx
    movsd   (%rcx), %xmm2           # A[i+1][j]
    
    # &A[i][j-1] = rax - 8
    lea     -8(%rax), %rcx
    movsd   (%rcx), %xmm3           # A[i][j-1]
    
    # &A[i][j+1] = rax + 8
    lea     8(%rax), %rcx
    movsd   (%rcx), %xmm4           # A[i][j+1]

    # Sum all 5 values
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    mulsd   %xmm5, %xmm0

    # Compute address of B[i][j] and store
    mov     %r10, %rax
    mul     %r13
    add     %r9, %rax
    sal     $3, %rax
    lea     (%r15, %rax), %rax
    movsd   %xmm0, (%rax)

    # Increment j
    inc     %r9
    jmp     .Ls1_j

    .Ls1_next_i:
    # Increment i
    inc     %r10
    jmp     .Ls1_i

    .Ls1_done:
    # -------------------------------------------------------
    # Step 2: A[i][j] = 0.2 * (B[i][j] + B[i-1][j] + B[i+1][j] + B[i][j-1] + B[i][j+1])
    # for i = 1..n-2, j = 1..n-2
    # -------------------------------------------------------
    mov     $1, %r10          # i = 1

    .Ls2_i:
    # Check if i < n-1
    mov     %r13, %rax
    dec     %rax
    cmp     %r10, %rax
    jge     .Ls2_done

    mov     $1, %r9           # j = 1

    .Ls2_j:
    # Check if j < n-1
    mov     %r13, %rax
    dec     %rax
    cmp     %r9, %rax
    jge     .Ls2_next_i

    # Compute byte offset: (i*n + j) * 8
    mov     %r10, %rax
    mul     %r13
    add     %r9, %rax
    sal     $3, %rax

    # Compute address of B[i][j]
    lea     (%r15, %rax), %rax   # rax = &B[i][j]

    # Load the 5 values from B
    movsd   (%rax), %xmm0           # B[i][j]
    
    # &B[(i-1)*n + j] = rax - rbx
    mov     %rax, %rcx
    sub     %rbx, %rcx
    movsd   (%rcx), %xmm1           # B[i-1][j]
    
    # &B[(i+1)*n + j] = rax + rbx
    mov     %rax, %rcx
    add     %rbx, %rcx
    movsd   (%rcx), %xmm2           # B[i+1][j]
    
    # &B[i][j-1] = rax - 8
    lea     -8(%rax), %rcx
    movsd   (%rcx), %xmm3           # B[i][j-1]
    
    # &B[i][j+1] = rax + 8
    lea     8(%rax), %rcx
    movsd   (%rcx), %xmm4           # B[i][j+1]

    # Sum all 5 values
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    mulsd   %xmm5, %xmm0

    # Compute address of A[i][j] and store
    mov     %r10, %rax
    mul     %r13
    add     %r9, %rax
    sal     $3, %rax
    lea     (%r14, %rax), %rax
    movsd   %xmm0, (%rax)

    # Increment j
    inc     %r9
    jmp     .Ls2_j

    .Ls2_next_i:
    # Increment i
    inc     %r10
    jmp     .Ls2_i

    .Ls2_done:
    # Decrement tsteps
    dec     %r12
    jnz     .Lloop_tsteps

    # Epilogue
    add     $32, %rsp
    pop     %rbx
    pop     %r12
    pop     %r13
    pop     %r14
    pop     %r15
    pop     %rbp
    ret

    .size jacobi2d, .-jacobi2d
