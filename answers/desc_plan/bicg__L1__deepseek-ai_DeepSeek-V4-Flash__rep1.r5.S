    .text
    .globl bicg

# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
# Arguments: %rdi=m, %rsi=n, %rdx=A, %rcx=s, %r8=q, %r9=p, 16(%rbp)=r (after prologue)
bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # align stack to 16 bytes

    # Save arguments - careful: we now have 6 pushes after %rbp
    movq    %rdi, %rbx          # m
    movq    %rsi, %r12          # n
    movq    %rdx, %r13          # A (will move per row)
    movq    %rcx, %r14          # s
    movq    %r8, -8(%rbp)       # q pointer
    movq    %r9, %r15           # p

    # r pointer is at 16(%rbp) + 5*8 = 56(%rbp) from current RBP
    movq    56(%rbp), %r10      # r pointer

    # Zero out s[0..m-1]
    xorl    %ecx, %ecx          # j = 0
.Lzero_loop:
    cmpq    %rbx, %rcx
    jge     .Lzero_done
    vxorpd  %xmm0, %xmm0, %xmm0
    movsd   %xmm0, (%r14,%rcx,8)
    incq    %rcx
    jmp     .Lzero_loop
.Lzero_done:

    # row byte stride = m * 8
    movq    %rbx, %rax
    shlq    $3, %rax
    movq    %rax, %r11          # row_stride

    # Outer loop over rows i = 0..n-1
    xorl    %r9d, %r9d          # i = 0
.Lrow_loop:
    cmpq    %r12, %r9
    jge     .Ldone

    # Load r[i]
    movq    %r9, %rcx
    shlq    $3, %rcx
    movsd   (%r10,%rcx), %xmm8

    # Initialize row sum accumulator to 0
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm7, %xmm7, %xmm7  # scalar accumulator for remainder

    # Set up row pointers
    movq    %r13, %rdx          # row_A = current row of A
    movq    %r15, %rdi          # p_ptr = p
    movq    %r14, %rsi          # s_ptr = s

    # Inner loop: process 4 columns at a time if m >= 4
    xorl    %r8d, %r8d          # j = 0
    movq    %rbx, %rcx
    subq    $4, %rcx            # max j for vector loop = m-4
    js      .Lremainder         # if m < 4, skip vector loop

.Lvec_loop:
    # Load A[j..j+3]
    vmovupd (%rdx,%r8,8), %ymm1
    # Load p[j..j+3]
    vmovupd (%rdi,%r8,8), %ymm2
    # Multiply for q sum: A[i][j] * p[j]
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    # Broadcast r[i]
    vbroadcastsd %xmm8, %ymm4
    # Compute r[i] * A[j..j+3]
    vmulpd  %ymm1, %ymm4, %ymm5
    # Load s[j..j+3] and add
    vmovupd (%rsi,%r8,8), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rsi,%r8,8)

    addq    $4, %r8
    cmpq    %rcx, %r8
    jle     .Lvec_loop

.Lremainder:
    # Handle remaining 0-3 columns scalar
    cmpq    %rbx, %r8
    jge     .Lrow_done

.Lscalar_loop:
    movsd   (%rdx,%r8,8), %xmm1  # A[i][j]
    movsd   (%rdi,%r8,8), %xmm2  # p[j]
    mulsd   %xmm1, %xmm2         # A[i][j] * p[j]
    vaddsd  %xmm2, %xmm7, %xmm7  # accumulate scalar q sum
    movsd   (%rsi,%r8,8), %xmm3  # s[j]
    mulsd   %xmm8, %xmm1         # r[i] * A[i][j]
    vaddsd  %xmm1, %xmm3, %xmm3  # s[j] + r[i]*A[i][j]
    movsd   %xmm3, (%rsi,%r8,8)  # store back to s[j]

    incq    %r8
    cmpq    %rbx, %r8
    jl      .Lscalar_loop

.Lrow_done:
    # Horizontal sum of ymm0 to get q[i]
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Add scalar remainder contribution
    vaddsd  %xmm7, %xmm0, %xmm0

    # Store q[i]
    movq    -8(%rbp), %rax      # q pointer
    movq    %r9, %rcx
    shlq    $3, %rcx
    movsd   %xmm0, (%rax,%rcx)

    # Advance A pointer to next row
    addq    %r11, %r13

    incq    %r9
    jmp     .Lrow_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
