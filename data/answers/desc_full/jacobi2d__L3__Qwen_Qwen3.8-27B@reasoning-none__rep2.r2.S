    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    subq    $8, %rsp

    movq    %rdi, %r12         # r12 = tsteps
    movq    %rsi, %r13         # r13 = n
    movq    %rdx, %r14         # r14 = A
    movq    %rcx, %r15         # r15 = B

    # r8  = i (row index)
    # r9  = j (col index)
    # r10 = n-2 (interior count)
    # rax = scratch for row offsets
    # rbx = &B[i][0]
    # r11 = &A[i+1][0] or similar (caller-saved, available)

    cmpq    $1, %r12
    jl      .Ldone
    cmpq    $3, %r13
    jl      .Ldone

    movq    %r13, %r10
    subq    $2, %r10           # r10 = n-2

    # Preload 0.2
    movsd   $.LC0, %xmm1

.Ltstep_loop:
    # ===== Pass 1: B[i][j] = 0.2*(A[i][j]+A[i-1][j]+A[i+1][j]+A[i][j-1]+A[i][j+1]) =====
    movq    $1, %r8            # i = 1

.Lrow1:
    # Compute row pointers
    # rowA_i   = A + i*n
    # rowA_im1 = A + (i-1)*n
    # rowA_ip1 = A + (i+1)*n
    # rowB_i   = B + i*n

    # Use rax for i*n computation
    movq    %r8, %rax
    imulq   %r13, %rax         # rax = i * n
    addq    %r14, %rax         # rax = &A[i][0]

    # &A[i-1][0]
    leaq    -1(%r8), %r11
    imulq   %r13, %r11         # r11 = (i-1)*n
    addq    %r14, %r11         # r11 = &A[i-1][0]

    # &A[i+1][0]
    leaq    1(%r8), %r11
    imulq   %r13, %r11         # r11 = (i+1)*n
    addq    %r14, %r11         # r11 = &A[i+1][0]
    # Wait, I overwrote r11. Let me use different registers.
    # I'll use: rax=&A[i][0], rbx=&B[i][0], r11=&A[i+1][0], r8 for i
    # For &A[i-1][0], I can compute it on the fly or store it.

    # Let me use: rax=&A[i][0], rbx=&B[i][0], r11=&A[i-1][0], r10 is interior count...
    # I need a 4th pointer. Let me use rax, rbx, r11, and one more.
    # r12=tsteps, r13=n, r14=A, r15=B, r8=i, r9=j, r10=n-2
    # Available: rax, rcx, rdx, rsi, rdi, r11
    # I'll use: rax=&A[i][0], rbx=&B[i][0], r11=&A[i+1][0], rcx=&A[i-1][0]

    # Recompute cleanly:
    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r14, %rax         # rax = &A[i][0]

    leaq    -1(%r8), %rcx
    imulq   %r13, %rcx
    addq    %r14, %rcx         # rcx = &A[i-1][0]

    leaq    1(%r8), %r11
    imulq   %r13, %r11
    addq    %r14, %r11         # r11 = &A[i+1][0]

    movq    %r8, %rbx
    imulq   %r13, %rbx
    addq    %r15, %rbx         # rbx = &B[i][0]

    movq    $1, %r9            # j = 1

.Lcol1:
    # rax = &A[i][0]
    # rcx = &A[i-1][0]
    # r11 = &A[i+1][0]
    # rbx = &B[i][0]
    # r9  = j

    # A[i][j]
    leaq    (%rax, %r9, 8), %rdx
    movsd   (%rdx), %xmm0

    # A[i-1][j]
    leaq    (%rcx, %r9, 8), %rdx
    movsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm0

    # A[i+1][j]
    leaq    (%r11, %r9, 8), %rdx
    movsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm0

    # A[i][j-1]
    leaq    -8(%rax, %r9, 8), %rdx
    movsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm0

    # A[i][j+1]
    leaq    8(%rax, %r9, 8), %rdx
    movsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm0

    # Multiply by 0.2
    mulsd   %xmm1, %xmm0

    # Store to B[i][j]
    leaq    (%rbx, %r9, 8), %rdx
    movsd   %xmm0, (%rdx)

    incq    %r9
    cmpq    %r10, %r9
    jle     .Lcol1

    # Next row
    incq    %r8
    cmpq    %r10, %r8
    jle     .Lrow1

    # ===== Pass 2: A[i][j] = 0.2*(B[i][j]+B[i-1][j]+B[i+1][j]+B[i][j-1]+B[i][j+1]) =====
    movq    $1, %r8            # i = 1

.Lrow2:
    # rax = &B[i][0]
    # rcx = &B[i-1][0]
    # r11 = &B[i+1][0]
    # rbx = &A[i][0]

    movq    %r8, %rax
    imulq   %r13, %rax
    addq    %r15, %rax         # rax = &B[i][0]

    leaq    -1(%r8), %rcx
    imulq   %r13, %rcx
    addq    %r15, %rcx         # rcx = &B[i-1][0]

    leaq    1(%r8), %r11
    imulq   %r13, %r11
    addq    %r15, %r11         # r11 = &B[i+1][0]

    movq    %r8, %rbx
    imulq   %r13, %rbx
    addq    %r14, %rbx         # rbx = &A[i][0]

    movq    $1, %r9            # j = 1

.Lcol2:
    # B[i][j]
    leaq    (%rax, %r9, 8), %rdx
    movsd   (%rdx), %xmm0

    # B[i-1][j]
    leaq    (%rcx, %r9, 8), %rdx
    movsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm0

    # B[i+1][j]
    leaq    (%r11, %r9, 8), %rdx
    movsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm0

    # B[i][j-1]
    leaq    -8(%rax, %r9, 8), %rdx
    movsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm0

    # B[i][j+1]
    leaq    8(%rax, %r9, 8), %rdx
    movsd   (%rdx), %xmm2
    addsd   %xmm2, %xmm0

    # Multiply by 0.2
    mulsd   %xmm1, %xmm0

    # Store to A[i][j]
    leaq    (%rbx, %r9, 8), %rdx
    movsd   %xmm0, (%rdx)

    incq    %r9
    cmpq    %r10, %r9
    jle     .Lcol2

    incq    %r8
    cmpq    %r10, %r8
    jle     .Lrow2

    decq    %r12
    jg      .Ltstep_loop

.Ldone:
    addq    $8, %rsp
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC0:
    .long   0x9999999a          # lower 32 bits of 0x3FC999999999999A
    .long   0x3fc9              # upper 32 bits of 0x3FC999999999999A

    .section .note.GNU-stack, "", @progbits
