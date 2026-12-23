    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

# Registers used:
#   rdi = tsteps (saved on stack)
#   rsi = n
#   rdx = A base
#   rcx = B base
#   r8  = row size in bytes (n * 8)
#   r9  = current row index i
#   r10 = current column index j
#   r11 = loop counter / pointer offsets
#   xmm0-xmm4 = stencil values, xmm5 = 0.2 constant

jacobi2d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    sub     $24, %rsp

    # Save arguments
    mov     %rdi, -8(%rbp)      # tsteps
    mov     %rsi, -16(%rbp)     # n
    mov     %rdx, -24(%rbp)     # A
    mov     %rcx, -32(%rbp)     # B

    # Precompute row size in bytes: n * 8
    mov     %rsi, %r8
    shl     $3, %r8             # r8 = n * 8

    # Precompute n-2 (for loop bounds)
    sub     $2, %rsi            # rsi = n-2 (reuse rsi)

    # Load 0.2 constant
    movsd   .Lconst_0p2(%rip), %xmm5

    # Main loop over t
    movq    $0, %rax            # t = 0
.Ltloop:
    mov     -8(%rbp), %rdi      # load tsteps
    cmp     %rax, %rdi
    jle     .Ldone              # if tsteps <= t, done

    # ---- First stencil: B from A ----
    mov     $1, %r9             # i = 1
.Liloop1:
    cmp     %rsi, %r9           # compare i with n-2
    jg      .Lnext1

    # Base pointer for row i in A: A + (i * n * 8)
    mov     %r9, %r11
    imul    %r8, %r11           # r11 = i * row_size
    mov     -24(%rbp), %rdx     # A
    add     %r11, %rdx          # rdx = A + i*row_size

    # Base pointer for row i in B: B + (i * n * 8)
    mov     %r9, %r11
    imul    %r8, %r11
    mov     -32(%rbp), %rcx     # B
    add     %r11, %rcx          # rcx = B + i*row_size

    mov     $1, %r10            # j = 1
.Ljloop1:
    cmp     %rsi, %r10
    jg      .Lnextj1

    # Compute pointer to A[i*n + j] (rdx + j*8)
    lea     (%rdx,%r10,8), %r11

    # Load values
    movsd   (%r11), %xmm0       # A[i*n+j]
    movsd   -8(%r11), %xmm1     # A[i*n+j-1]
    movsd   8(%r11), %xmm2      # A[i*n+j+1]
    movsd   -8(%r8,%r11), %xmm3 # A[(i-1)*n+j] (row above)
    movsd   (%r8,%r11), %xmm4   # A[(i+1)*n+j] (row below)

    # Sum: xmm0 + xmm1 + xmm2 + xmm3 + xmm4
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm5, %xmm0

    # Store to B[i*n + j] (rcx + j*8)
    lea     (%rcx,%r10,8), %r11
    movsd   %xmm0, (%r11)

    inc     %r10
    jmp     .Ljloop1
.Lnextj1:
    inc     %r9
    jmp     .Liloop1
.Lnext1:

    # ---- Second stencil: A from B ----
    mov     $1, %r9             # i = 1
.Liloop2:
    cmp     %rsi, %r9
    jg      .Lnext2

    # Base pointer for row i in B: B + (i * n * 8)
    mov     %r9, %r11
    imul    %r8, %r11           # i * row_size
    mov     -32(%rbp), %rcx     # B
    add     %r11, %rcx          # rcx = B + i*row_size

    # Base pointer for row i in A: A + (i * n * 8)
    mov     %r9, %r11
    imul    %r8, %r11
    mov     -24(%rbp), %rdx     # A
    add     %r11, %rdx          # rdx = A + i*row_size

    mov     $1, %r10            # j = 1
.Ljloop2:
    cmp     %rsi, %r10
    jg      .Lnextj2

    # Compute pointer to B[i*n + j] (rcx + j*8)
    lea     (%rcx,%r10,8), %r11

    # Load values
    movsd   (%r11), %xmm0       # B[i*n+j]
    movsd   -8(%r11), %xmm1     # B[i*n+j-1]
    movsd   8(%r11), %xmm2      # B[i*n+j+1]
    movsd   -8(%r8,%r11), %xmm3 # B[(i-1)*n+j]
    movsd   (%r8,%r11), %xmm4   # B[(i+1)*n+j]

    # Sum
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm5, %xmm0

    # Store to A[i*n + j] (rdx + j*8)
    lea     (%rdx,%r10,8), %r11
    movsd   %xmm0, (%r11)

    inc     %r10
    jmp     .Ljloop2
.Lnextj2:
    inc     %r9
    jmp     .Liloop2
.Lnext2:

    inc     %rax               # t++
    jmp     .Ltloop

.Ldone:
    add     $24, %rsp
    pop     %rbx
    pop     %rbp
    ret

.section .rodata
.Lconst_0p2:
    .double 0.2
