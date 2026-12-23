.text
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    # Push callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r11      # r11 = tsteps (callee-saved)
    movq    %rsi, %r12      # r12 = n (callee-saved)
    movq    %rdx, %r13      # r13 = A (callee-saved)
    movq    %rcx, %r14      # r14 = B (callee-saved)

    # If tsteps <= 0, return immediately
    cmpq    $0, %r11
    jle     .Ldone

    # Precompute
    leaq    (, %r12, 8), %r8   # r8 = n * 8
    movq    %r12, %r10         # r10 = n (for comparison)
    decq    %r10               # r10 = n-1

    # Initialize src/dst
    movq    %r13, %r15      # r15 = src (A initially)
    movq    %r14, %rbx      # rbx = dst (B initially)

.Louter_loop:
    # r15 = src, rbx = dst
    # Row loop: i = 1 to n-2
    movq    $1, %rdi        # rdi = row index i (caller-saved)

.Lrow_loop:
    cmpq    %r10, %rdi      # compare i with n-1
    jge     .Lswap_and_decr

    # Compute row pointers
    movq    %rdi, %rax
    imulq   %r12, %rax      # rax = i * n
    leaq    (, %rax, 8), %rax  # rax = row offset in bytes

    leaq    (%r15, %rax), %rsi    # rsi = &src[i][0]
    leaq    (%rbx, %rax), %rdx    # rdx = &dst[i][0]

    # rcx = &src[i-1][0] = rsi - r8
    leaq    (%rsi, %r8), %rcx     # rcx = rsi + r8
    subq    %r8, %rcx              # rcx = rsi - r8 (now &src[i-1][0])

    # r9 = &src[i+1][0] = rsi + r8
    leaq    (%rsi, %r8), %r9

    # Col loop: j = 1 to n-2
    movq    $1, %rax        # rax = col index j

.Lcol_loop:
    cmpq    %r10, %rax      # compare j with n-1
    jge     .Lnext_row

    leaq    (, %rax, 8), %rax  # rax = col offset in bytes

    # Load 5 values
    movsd   (%rsi, %rax), %xmm0    # src[i][j]
    movsd   -8(%rsi, %rax), %xmm1  # src[i][j-1]
    movsd   8(%rsi, %rax), %xmm2   # src[i][j+1]
    movsd   (%rcx, %rax), %xmm3    # src[i-1][j]
    movsd   (%r9, %rax), %xmm4     # src[i+1][j]

    # Sum
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0

    # Multiply by 0.2
    movsd   .LC0(%rip), %xmm5
    mulsd   %xmm5, %xmm0

    # Store
    movsd   %xmm0, (%rdx, %rax)

    incq    %rax
    jmp     .Lcol_loop

.Lnext_row:
    incq    %rdi
    jmp     .Lrow_loop

.Lswap_and_decr:
    # Swap src and dst
    movq    %r15, %rax
    movq    %rbx, %r15
    movq    %rax, %rbx

    decq    %r11
    jg      .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d

.align 8
.LC0:
    .double 0.2
