    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $40, %rsp

    # Save arguments
    mov     %rdi, -24(%rbp)      # tsteps
    mov     %rsi, -32(%rbp)      # n
    mov     %rdx, -40(%rbp)      # A
    mov     %rcx, -48(%rbp)      # B

    # Check if n <= 2 (shouldn't happen, but guard)
    cmp     $3, %rsi
    jl      .Ldone

    # Compute n-2 (p)
    lea     -2(%rsi), %rax       # n-2
    mov     %rax, -16(%rbp)      # store n-2

    # Main loop over t
    xor     %r15, %r15           # t = 0
.Ltloop:
    mov     -32(%rbp), %rax     # n
    cmp     %r15, %rax          # t >= n? (just comparing with n, but should check tsteps)
    # Actually we need tsteps, not n
    mov     -24(%rbp), %rax
    cmp     %r15, %rax
    jle     .Ldone

    # ---- First stencil: B from A ----
    # for i = 1 to n-2
    mov     $1, %r12             # i = 1
.Liloop1:
    cmp     -16(%rbp), %r12     # i <= n-2?
    jg      .Lnext1

    # Compute base pointers for row i in A and B
    mov     -32(%rbp), %rax     # n
    imul    %r12, %rax          # i*n
    lea     (%rax,%rax,8), %rbx # 8*i*n (offset in bytes)
    mov     -40(%rbp), %rdx     # A
    add     %rbx, %rdx          # A + i*n*8 (row start offset, but we need +1 element)
    # Actually easier: compute addresses directly

    # For j = 1 to n-2
    mov     $1, %r13             # j = 1
.Ljloop1:
    cmp     -16(%rbp), %r13     # j <= n-2?
    jg      .Lnextj1

    # Compute A[i*n + j], A[i*n + j-1], A[i*n + j+1], A[(i-1)*n + j], A[(i+1)*n + j]
    # base = A + (i*n + j)*8
    # We'll compute with pointer arithmetic

    mov     -32(%rbp), %rax     # n
    imul    %r12, %rax          # i*n
    add     %r13, %rax          # i*n + j
    lea     (,%rax,8), %rbx     # *8 = offset bytes
    mov     -40(%rbp), %rdx     # A base
    add     %rbx, %rdx          # ptr = A + offset

    # Load values
    movsd   (%rdx), %xmm0       # A[i*n+j]
    movsd   -8(%rdx), %xmm1     # A[i*n+j-1]
    movsd   8(%rdx), %xmm2      # A[i*n+j+1]
    movsd   -8(%rdx, %rax, 8), %xmm3  # wrong, need to handle row offsets separately

    # Recompute row offsets properly
    mov     -32(%rbp), %rcx     # n
    mov     %r12, %rax          # i
    imul    %rcx, %rax          # i*n
    add     %r13, %rax          # i*n + j

    # A[i*n + j]
    mov     -40(%rbp), %rdx
    lea     (,%rax,8), %rbx
    add     %rbx, %rdx
    movsd   (%rdx), %xmm0

    # A[i*n + j-1]
    movsd   -8(%rdx), %xmm1

    # A[i*n + j+1]
    movsd   8(%rdx), %xmm2

    # A[(i-1)*n + j]
    mov     %r12, %rcx
    dec     %rcx               # i-1
    imul    -32(%rbp), %rcx    # (i-1)*n
    add     %r13, %rcx         # (i-1)*n + j
    mov     -40(%rbp), %rdx
    lea     (,%rcx,8), %rbx
    add     %rbx, %rdx
    movsd   (%rdx), %xmm3

    # A[(i+1)*n + j]
    mov     %r12, %rcx
    inc     %rcx               # i+1
    imul    -32(%rbp), %rcx    # (i+1)*n
    add     %r13, %rcx         # (i+1)*n + j
    mov     -40(%rbp), %rdx
    lea     (,%rcx,8), %rbx
    add     %rbx, %rdx
    movsd   (%rdx), %xmm4

    # Sum: xmm0 + xmm1 + xmm2 + xmm3 + xmm4
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    # Multiply by 0.2
    mulsd   .Lconst_0p2(%rip), %xmm0

    # Store to B[i*n + j]
    mov     -32(%rbp), %rax
    imul    %r12, %rax          # i*n
    add     %r13, %rax          # i*n + j
    lea     (,%rax,8), %rbx
    mov     -48(%rbp), %rdx     # B
    add     %rbx, %rdx
    movsd   %xmm0, (%rdx)

    inc     %r13
    jmp     .Ljloop1
.Lnextj1:
    inc     %r12
    jmp     .Liloop1
.Lnext1:

    # ---- Second stencil: A from B ----
    mov     $1, %r12             # i = 1
.Liloop2:
    cmp     -16(%rbp), %r12
    jg      .Lnext2

    mov     $1, %r13             # j = 1
.Ljloop2:
    cmp     -16(%rbp), %r13
    jg      .Lnextj2

    # Compute B[i*n + j] etc
    mov     -32(%rbp), %rax
    imul    %r12, %rax          # i*n
    add     %r13, %rax          # i*n + j

    # B[i*n + j]
    mov     -48(%rbp), %rdx
    lea     (,%rax,8), %rbx
    add     %rbx, %rdx
    movsd   (%rdx), %xmm0

    # B[i*n + j-1]
    movsd   -8(%rdx), %xmm1

    # B[i*n + j+1]
    movsd   8(%rdx), %xmm2

    # B[(i-1)*n + j]
    mov     %r12, %rcx
    dec     %rcx
    imul    -32(%rbp), %rcx
    add     %r13, %rcx
    mov     -48(%rbp), %rdx
    lea     (,%rcx,8), %rbx
    add     %rbx, %rdx
    movsd   (%rdx), %xmm3

    # B[(i+1)*n + j]
    mov     %r12, %rcx
    inc     %rcx
    imul    -32(%rbp), %rcx
    add     %r13, %rcx
    mov     -48(%rbp), %rdx
    lea     (,%rcx,8), %rbx
    add     %rbx, %rdx
    movsd   (%rdx), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .Lconst_0p2(%rip), %xmm0

    # Store to A[i*n + j]
    mov     -32(%rbp), %rax
    imul    %r12, %rax
    add     %r13, %rax
    lea     (,%rax,8), %rbx
    mov     -40(%rbp), %rdx
    add     %rbx, %rdx
    movsd   %xmm0, (%rdx)

    inc     %r13
    jmp     .Ljloop2
.Lnextj2:
    inc     %r12
    jmp     .Liloop2
.Lnext2:

    inc     %r15               # t++
    jmp     .Ltloop

.Ldone:
    add     $40, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.section .rodata
.Lconst_0p2:
    .double 0.2
