    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp

    # Save arguments
    mov     %rdi, %r12          # tsteps
    mov     %rsi, %r13          # n
    mov     %rdx, %r14          # A
    mov     %rcx, %r15          # B

    # Precompute row size in bytes: n * 8
    mov     %r13, %r8
    shl     $3, %r8             # r8 = n * 8

    # Precompute n-2 (for loop bounds)
    mov     %r13, %rsi
    sub     $2, %rsi            # rsi = n-2

    # Load 0.2 constant
    movsd   .Lconst_0p2(%rip), %xmm5

    # Main loop over t
    xor     %rax, %rax          # t = 0
.Ltloop:
    cmp     %r12, %rax
    jge     .Ldone              # if t >= tsteps, done

    # ---- First stencil: B from A ----
    mov     $1, %rbx            # i = 1
.Liloop1:
    cmp     %rsi, %rbx
    jg      .Lnext1

    # Compute row offsets
    mov     %rbx, %rcx
    imul    %r8, %rcx           # offset = i * row_size
    
    # A row pointer: A + offset
    lea     (%r14,%rcx), %rdx   # rdx = A + i*row_size
    # B row pointer: B + offset
    lea     (%r15,%rcx), %rcx   # rcx = B + i*row_size

    mov     $1, %r9             # j = 1
.Ljloop1:
    cmp     %rsi, %r9
    jg      .Lnextj1

    # Compute address of A[i*n + j]
    lea     (%rdx,%r9,8), %r10

    # Load stencil values
    movsd   (%r10), %xmm0       # A[i*n+j]
    movsd   -8(%r10), %xmm1     # A[i*n+j-1]
    movsd   8(%r10), %xmm2      # A[i*n+j+1]
    # Row above
    mov     %r10, %r11
    sub     %r8, %r11
    movsd   (%r11), %xmm3       # A[(i-1)*n+j]
    # Row below
    mov     %r10, %r11
    add     %r8, %r11
    movsd   (%r11), %xmm4       # A[(i+1)*n+j]

    # Sum and multiply
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm5, %xmm0

    # Store to B[i*n + j]
    lea     (%rcx,%r9,8), %r10
    movsd   %xmm0, (%r10)

    inc     %r9
    jmp     .Ljloop1
.Lnextj1:
    inc     %rbx
    jmp     .Liloop1
.Lnext1:

    # ---- Second stencil: A from B ----
    mov     $1, %rbx            # i = 1
.Liloop2:
    cmp     %rsi, %rbx
    jg      .Lnext2

    # Compute row offsets
    mov     %rbx, %rcx
    imul    %r8, %rcx           # offset = i * row_size
    
    # B row pointer: B + offset
    lea     (%r15,%rcx), %rdx   # rdx = B + i*row_size
    # A row pointer: A + offset
    lea     (%r14,%rcx), %rcx   # rcx = A + i*row_size

    mov     $1, %r9             # j = 1
.Ljloop2:
    cmp     %rsi, %r9
    jg      .Lnextj2

    # Compute address of B[i*n + j]
    lea     (%rdx,%r9,8), %r10

    # Load stencil values from B
    movsd   (%r10), %xmm0       # B[i*n+j]
    movsd   -8(%r10), %xmm1     # B[i*n+j-1]
    movsd   8(%r10), %xmm2      # B[i*n+j+1]
    # Row above
    mov     %r10, %r11
    sub     %r8, %r11
    movsd   (%r11), %xmm3       # B[(i-1)*n+j]
    # Row below
    mov     %r10, %r11
    add     %r8, %r11
    movsd   (%r11), %xmm4       # B[(i+1)*n+j]

    # Sum and multiply
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm5, %xmm0

    # Store to A[i*n + j]
    lea     (%rcx,%r9,8), %r10
    movsd   %xmm0, (%r10)

    inc     %r9
    jmp     .Ljloop2
.Lnextj2:
    inc     %rbx
    jmp     .Liloop2
.Lnext2:

    inc     %rax               # t++
    jmp     .Ltloop

.Ldone:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.section .rodata
.Lconst_0p2:
    .double 0.2
