    .text
    .globl jacobi2d
    .type jacobi2d, @function

    .section .rodata
    .align 8
    .Lconst_0_2:
    .double 0.2
    .section .rodata
    .align 32
    .Lconst_0_2_ymm:
    .dword  0x3fcccccdcccccd, 0x3fcccccdcccccd, 0x3fcccccdcccccd, 0x3fcccccdcccccd
    .dword  0x3fcccccdcccccd, 0x3fcccccdcccccd, 0x3fcccccdcccccd, 0x3fcccccdcccccd

    .section .text
jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12       # r12 = tsteps
    movq    %rsi, %r13       # r13 = n
    movq    %rdx, %r14       # r14 = A
    movq    %rcx, %r15       # r15 = B

    # stride = n * 8
    movq    %r13, %r8
    shlq    $3, %r8          # r8 = stride

    # n_minus_2 = n - 2 (max interior index, also count of interior rows)
    leaq    -2(%r13), %r9    # r9 = n - 2

    # Load scale constant
    vmovaps .Lconst_0_2_ymm(%rip), %ymm6   # ymm6 = 0.2 broadcast
    vzeroupper

    # Outer loop: tsteps iterations
    testq   %r12, %r12
    jle     .Ldone

.Louter:
    # ============ Step 1: B <- f(A) ============
    movq    $1, %r11         # i = 1

.Lrow_ab:
    # Compute row pointers
    movq    %r11, %rax
    imulq   %r8, %rax        # rax = i * stride
    addq    %r14, %rax       # rax = A_row_i
    movq    %rax, %r10       # r10 = A_row_i

    movq    %r10, %rbx
    subq    %r8, %rbx        # rbx = A_row_(i-1)

    movq    %r10, %rcx
    addq    %r8, %rcx        # rcx = A_row_(i+1)

    # B_row_i
    movq    %r11, %rax
    imulq   %r8, %rax
    addq    %r15, %rax       # rax = B_row_i
    movq    %rax, %rdx       # rdx = B_row_i

    # j loop: j from 1 to n-2
    movq    $1, %rax         # rax = j

.Lcol_ab:
    movq    %rax, %r11
    imulq   $8, %r11         # r11 = j * 8 (byte offset)

    # Load 5 scalars
    movsd   0(%r10, %r11, 1), %xmm0     # A[i][j]
    movsd   -8(%r10, %r11, 1), %xmm1    # A[i][j-1]
    movsd   8(%r10, %r11, 1), %xmm2     # A[i][j+1]
    movsd   0(%rbx, %r11, 1), %xmm3     # A[i-1][j]
    movsd   0(%rcx, %r11, 1), %xmm4     # A[i+1][j]

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .Lconst_0_2(%rip), %xmm0

    movsd   %xmm0, 0(%rdx, %r11, 1)

    addq    $1, %rax
    cmpq    %r9, %rax        # r9 = n-2
    jle     .Lcol_ab

    # Next row
    addq    $1, %r11
    cmpq    %r9, %r11
    jle     .Lrow_ab

    # ============ Step 2: A <- f(B) ============
    movq    $1, %r11         # i = 1

.Lrow_ba:
    # Compute row pointers (source = B, dest = A)
    movq    %r11, %rax
    imulq   %r8, %rax
    addq    %r15, %rax       # rax = B_row_i
    movq    %rax, %r10       # r10 = B_row_i (source)

    movq    %r10, %rbx
    subq    %r8, %rbx        # rbx = B_row_(i-1)

    movq    %r10, %rcx
    addq    %r8, %rcx        # rcx = B_row_(i+1)

    # A_row_i (destination)
    movq    %r11, %rax
    imulq   %r8, %rax
    addq    %r14, %rax       # rax = A_row_i
    movq    %rax, %rdx       # rdx = A_row_i (destination)

    # j loop
    movq    $1, %rax         # rax = j

.Lcol_ba:
    movq    %rax, %r11
    imulq   $8, %r11         # r11 = j * 8

    movsd   0(%r10, %r11, 1), %xmm0     # B[i][j]
    movsd   -8(%r10, %r11, 1), %xmm1    # B[i][j-1]
    movsd   8(%r10, %r11, 1), %xmm2     # B[i][j+1]
    movsd   0(%rbx, %r11, 1), %xmm3     # B[i-1][j]
    movsd   0(%rcx, %r11, 1), %xmm4     # B[i+1][j]

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   .Lconst_0_2(%rip), %xmm0

    movsd   %xmm0, 0(%rdx, %r11, 1)

    addq    $1, %rax
    cmpq    %r9, %rax
    jle     .Lcol_ba

    # Next row
    addq    $1, %r11
    cmpq    %r9, %r11
    jle     .Lrow_ba

    # Decrement tsteps
    subq    $1, %r12
    testq   %r12, %r12
    jg      .Louter

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size jacobi2d, .-jacobi2d
    .section .note.GNU-stack,"",@progbits
