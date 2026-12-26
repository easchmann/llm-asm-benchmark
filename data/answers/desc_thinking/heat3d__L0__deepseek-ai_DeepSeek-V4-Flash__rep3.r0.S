    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # Compute n^2 and n^3 offsets
    movq    %r13, %rax
    imulq   %rax, %rax          # rax = n^2
    movq    %rax, %r10          # r10 = n^2
    imulq   %r13, %rax          # rax = n^3
    movq    %rax, %r11          # r11 = n^3

    # Outer loop over tsteps
    xorl    %r8d, %r8d          # t = 0
.Ltloop:
    cmpq    %r12, %r8
    jae     .Ldone

    # ---------- Compute B from A ----------
    movq    %r13, %rax
    subq    $2, %rax            # n-2
    movq    %rax, %rbx          # rbx = n-2 (loop counter for i)

    # i loop (1 to n-2)
    movq    $1, %rdi            # i = 1
.Liloop1:
    cmpq    %rbx, %rdi
    jg      .Lendiloop1

    # j loop (1 to n-2)
    movq    $1, %rsi            # j = 1
.Ljloop1:
    cmpq    %rbx, %rsi
    jg      .Lendjloop1

    # Compute base offsets for A and B
    # Offset for A[i][j][k] = ((i*n + j)*n + k)
    movq    %rdi, %rax
    imulq   %r13, %rax
    addq    %rsi, %rax
    imulq   %r13, %rax          # rax = (i*n + j)*n
    movq    %rax, %r9           # r9 = base offset for current i,j

    # k loop (1 to n-2)
    movq    $1, %rcx            # k = 1
.Lkloop1:
    cmpq    %rbx, %rcx
    jg      .Lendkloop1

    # Compute indices
    # A[i+1][j][k] = A + base + n^2 + k
    # A[i-1][j][k] = A + base - n^2 + k
    # A[i][j+1][k] = A + base + n + k
    # A[i][j-1][k] = A + base - n + k
    # A[i][j][k+1] = A + base + 1 + k
    # A[i][j][k-1] = A + base - 1 + k
    # A[i][j][k]   = A + base + k

    leaq    (%r14,%r9), %rax    # A + base
    movsd   (%rax,%rcx,8), %xmm0   # A[i][j][k]

    # Load neighbors
    movsd   (%rax,%rcx,8), %xmm1   # center (will need for coeff)
    movsd   8(%rax,%rcx,8), %xmm2  # A[i][j][k+1]
    movsd   -8(%rax,%rcx,8), %xmm3 # A[i][j][k-1]

    # Add/subtract for each direction
    # x-direction: (A[i+1] - 2*A[i] + A[i-1]) * 0.125
    movsd   (%rax,%rcx,8), %xmm4
    movsd   (%rax,%rcx,8), %xmm5
    # Need to load A[i+1][j][k] and A[i-1][j][k]
    movq    %r9, %rdx
    addq    %r10, %rdx          # base + n^2
    leaq    (%r14,%rdx), %rbp
    movsd   (%rbp,%rcx,8), %xmm6   # A[i+1][j][k]
    subq    %r10, %rdx
    subq    %r10, %rdx          # base - n^2
    leaq    (%r14,%rdx), %rbp
    movsd   (%rbp,%rcx,8), %xmm7   # A[i-1][j][k]

    # x = A[i+1] - 2*A[i] + A[i-1]
    movsd   %xmm6, %xmm4
    subsd   %xmm0, %xmm4
    subsd   %xmm0, %xmm4
    addsd   %xmm7, %xmm4
    mulsd   .Lc125(%rip), %xmm4

    # y-direction: (A[i][j+1] - 2*A[i][j] + A[i][j-1]) * 0.125
    movq    %r9, %rdx
    addq    %r13, %rdx          # base + n
    leaq    (%r14,%rdx), %rbp
    movsd   (%rbp,%rcx,8), %xmm6   # A[i][j+1][k]
    subq    %r13, %rdx
    subq    %r13, %rdx          # base - n
    leaq    (%r14,%rdx), %rbp
    movsd   (%rbp,%rcx,8), %xmm7   # A[i][j-1][k]

    movsd   %xmm6, %xmm5
    subsd   %xmm0, %xmm5
    subsd   %xmm0, %xmm5
    addsd   %xmm7, %xmm5
    mulsd   .Lc125(%rip), %xmm5

    # z-direction: (A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1]) * 0.125
    movsd   %xmm2, %xmm6
    subsd   %xmm0, %xmm6
    subsd   %xmm0, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   .Lc125(%rip), %xmm6

    # Sum all + center
    addsd   %xmm4, %xmm0
    addsd   %xmm5, %xmm0
    addsd   %xmm6, %xmm0

    # Store to B[i][j][k]
    leaq    (%r15,%r9), %rax    # B + base
    movsd   %xmm0, (%rax,%rcx,8)

    incq    %rcx
    jmp     .Lkloop1
.Lendkloop1:
    incq    %rsi
    jmp     .Ljloop1
.Lendjloop1:
    incq    %rdi
    jmp     .Liloop1
.Lendiloop1:

    # ---------- Compute A from B ----------
    movq    %r13, %rax
    subq    $2, %rax
    movq    %rax, %rbx

    movq    $1, %rdi            # i = 1
.Liloop2:
    cmpq    %rbx, %rdi
    jg      .Lendiloop2

    movq    $1, %rsi            # j = 1
.Ljloop2:
    cmpq    %rbx, %rsi
    jg      .Lendjloop2

    # Compute base offset
    movq    %rdi, %rax
    imulq   %r13, %rax
    addq    %rsi, %rax
    imulq   %r13, %rax
    movq    %rax, %r9

    movq    $1, %rcx            # k = 1
.Lkloop2:
    cmpq    %rbx, %rcx
    jg      .Lendkloop2

    # Similar to above but using B instead of A
    leaq    (%r15,%r9), %rax    # B + base
    movsd   (%rax,%rcx,8), %xmm0   # B[i][j][k]

    movsd   8(%rax,%rcx,8), %xmm2  # B[i][j][k+1]
    movsd   -8(%rax,%rcx,8), %xmm3 # B[i][j][k-1]

    # x-direction
    movq    %r9, %rdx
    addq    %r10, %rdx
    leaq    (%r15,%rdx), %rbp
    movsd   (%rbp,%rcx,8), %xmm6   # B[i+1][j][k]
    subq    %r10, %rdx
    subq    %r10, %rdx
    leaq    (%r15,%rdx), %rbp
    movsd   (%rbp,%rcx,8), %xmm7   # B[i-1][j][k]

    movsd   %xmm6, %xmm4
    subsd   %xmm0, %xmm4
    subsd   %xmm0, %xmm4
    addsd   %xmm7, %xmm4
    mulsd   .Lc125(%rip), %xmm4

    # y-direction
    movq    %r9, %rdx
    addq    %r13, %rdx
    leaq    (%r15,%rdx), %rbp
    movsd   (%rbp,%rcx,8), %xmm6   # B[i][j+1][k]
    subq    %r13, %rdx
    subq    %r13, %rdx
    leaq    (%r15,%rdx), %rbp
    movsd   (%rbp,%rcx,8), %xmm7   # B[i][j-1][k]

    movsd   %xmm6, %xmm5
    subsd   %xmm0, %xmm5
    subsd   %xmm0, %xmm5
    addsd   %xmm7, %xmm5
    mulsd   .Lc125(%rip), %xmm5

    # z-direction
    movsd   %xmm2, %xmm6
    subsd   %xmm0, %xmm6
    subsd   %xmm0, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   .Lc125(%rip), %xmm6

    addsd   %xmm4, %xmm0
    addsd   %xmm5, %xmm0
    addsd   %xmm6, %xmm0

    leaq    (%r14,%r9), %rax    # A + base
    movsd   %xmm0, (%rax,%rcx,8)

    incq    %rcx
    jmp     .Lkloop2
.Lendkloop2:
    incq    %rsi
    jmp     .Ljloop2
.Lendjloop2:
    incq    %rdi
    jmp     .Liloop2
.Lendiloop2:

    # Increment t and loop
    incq    %r8
    jmp     .Ltloop

.Ldone:
    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.Lc125:
    .double 0.125

    .size heat3d, .-heat3d
