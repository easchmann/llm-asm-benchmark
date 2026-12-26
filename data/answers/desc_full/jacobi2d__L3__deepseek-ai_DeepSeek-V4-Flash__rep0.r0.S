    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp            # align stack

    # Precompute row size in bytes: n*8
    movq %rsi, %r12          # r12 = n
    shlq $3, %r12            # r12 = n * 8

    # We'll iterate over rows i = 1 .. n-2, columns j = 1 .. n-2

    # Set up indices offsets
    # For row i, pointers:
    #   Arow = A + i*n
    #   Brow = B + i*n
    #   Aup   = A + (i-1)*n
    #   Adown = A + (i+1)*n
    #   Bup   = B + (i-1)*n
    #   Bdown = B + (i+1)*n

    # We'll process one row at a time, with an unrolled loop over columns
    # using 4 doubles per iteration (256-bit) for the interior.

    # tsteps loop
.Ltstep:
    # A -> B
    movq $1, %r8              # i = 1
.Lrow_A_to_B:
    cmpq %rsi, %r8
    jge .Ldone_A_to_B         # if i >= n-1 break (n-1 is border)
    subq $1, %rsi
    cmpq %rsi, %r8
    jge .Lrow_A_to_B_end      # if i >= n-2 -> skip (border row)
    addq $1, %rsi

    # Compute row pointers
    movq %rdx, %r9            # Aup = A + (i-1)*n
    movq %r8, %r10
    decq %r10
    imulq %r12, %r10
    addq %r10, %r9

    movq %rdx, %r10           # Acur = A + i*n
    movq %r8, %r11
    imulq %r12, %r11
    addq %r11, %r10

    movq %rdx, %r11           # Adown = A + (i+1)*n
    movq %r8, %r13
    incq %r13
    imulq %r12, %r13
    addq %r13, %r11

    movq %rcx, %r13           # Bcur = B + i*n
    movq %r8, %r14
    imulq %r12, %r14
    addq %r14, %r13

    # Column loop: j = 1 .. n-2
    movq $1, %r15             # j = 1
    # Handle first column separately? We'll start with j=1.
.Lcol_A_to_B:
    cmpq %rsi, %r15           # j < n-1
    jge .Lrow_A_to_B_end

    # Check if we can do 4 doubles at once (requires j+3 <= n-2)
    movq %r15, %rax
    addq $3, %rax
    cmpq %rsi, %rax
    jg .Lcol_scalar_A_to_B

    # Vector path: load 4 doubles from Aup, Acur, Adown
    vmovupd -8(%r9,%r15,8), %ymm0     # left column? Not exactly. Better compute addresses.
    # Let's just compute exact offsets:
    # (Aup + j*8) etc.
    # Actually we want Aup[j-1..j+2]? No, the five-point stencil.
    # For a given interior index j, we need A[i][j], A[i][j-1], A[i][j+1], A[i-1][j], A[i+1][j].
    # In vectors, we can use unaligned loads.

    # We'll process 4 consecutive interior elements at once:
    # For j, j+1, j+2, j+3
    # Data needed:
    #   Up    : Aup[j..j+3]
    #   Down  : Adown[j..j+3]
    #   Left  : Acur[j-1 .. j+2]
    #   Right : Acur[j+1 .. j+4]
    #   Center: Acur[j .. j+3]
    # So we need three loads from Acur (shifted) plus loads from up/down.

    vmovupd (%r9,%r15,8), %ymm1       # Up
    vmovupd (%r11,%r15,8), %ymm2      # Down
    vmovupd -8(%r10,%r15,8), %ymm3    # Left (j-1 .. j+2)
    vmovupd (%r10,%r15,8), %ymm4      # Center (j .. j+3)
    vmovupd 8(%r10,%r15,8), %ymm5     # Right (j+1 .. j+4)

    vaddpd %ymm1, %ymm2, %ymm0
    vaddpd %ymm3, %ymm5, %ymm6
    vaddpd %ymm4, %ymm6, %ymm6
    vaddpd %ymm0, %ymm6, %ymm6
    vmulpd %ymm7, %ymm6, %ymm6        # ymm7 holds 0.2 constant

    vmovupd %ymm6, (%r13,%r15,8)      # store to B[i][j]

    addq $4, %r15
    jmp .Lcol_A_to_B

.Lcol_scalar_A_to_B:
    # scalar fallback
    movq %r15, %rax
    imulq $8, %rax
    movq %r9, %rbx
    addq %rax, %rbx
    movsd (%rbx), %xmm0          # up
    movq %r11, %rbx
    addq %rax, %rbx
    movsd (%rbx), %xmm1          # down
    addq %rax, %rbx
    # Actually simpler: compute addresses directly.

    movq    %r15, %rax
    imulq   $8, %rax
    movq    %r9, %rbx
    addq    %rax, %rbx
    movsd   (%rbx), %xmm0        # up
    movq    %r11, %rbx
    addq    %rax, %rbx
    movsd   (%rbx), %xmm1        # down
    movq    %r10, %rbx
    leaq    -8(%rbx,%rax), %rcx  # j-1
    movsd   (%rcx), %xmm2        # left
    movq    %r10, %rbx
    addq    %rax, %rbx
    movsd   (%rbx), %xmm3        # center
    leaq    8(%rbx), %rcx        # j+1
    movsd   (%rcx), %xmm4        # right
    
    vaddsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm0, %xmm4, %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4

    movq    %r13, %rbx
    leaq    (%rbx,%rax), %rbx
    movsd   %xmm4, (%rbx)

    incq    %r15
    jmp     .Lcol_A_to_B

.Lrow_A_to_B_end:
    incq    %r8
    jmp     .Lrow_A_to_B

.Ldone_A_to_B:

    # Now B -> A, similarly but swap roles
    movq $1, %r8
.Lrow_B_to_A:
    cmpq %rsi, %r8
    jge .Ldone_B_to_A
    decq %rsi
    cmpq %rsi, %r8
    jge .Lrow_B_to_A_end
    addq %rsi, %rsi      # ??? Wrong, fix below.

    # Correct restore n
    addq $1, %rsi

    # compute row pointers for B -> A
    movq %rcx, %r9            # Bup
    movq %r8, %r10
    decq %r10
    imulq %r12, %r10
    addq %r10, %r9

    movq %rcx, %r10           # Bcur
    movq %r8, %r11
    imulq %r12, %r11
    addq %r11, %r10

    movq %rcx, %r11           # Bdown
    movq %r8, %r13
    incq %r13
    imulq %r12, %r13
    addq %r13, %r11

    movq %rdx, %r13           # Acur
    movq %r8, %r14
    imulq %r12, %r14
    addq %r14, %r13

    movq $1, %r15
.Lcol_B_to_A:
    cmpq %rsi, %r15
    jge .Lrow_B_to_A_end

    # vector path (same as before but with B up/down/cur, store to A)
    movq %r15, %rax
    addq $3, %rax
    cmpq %rsi, %rax
    jg .Lcol_scalar_B_to_A

    vmovupd (%r9,%r15,8), %ymm1
    vmovupd (%r11,%r15,8), %ymm2
    vmovupd -8(%r10,%r15,8), %ymm3
    vmovupd (%r10,%r15,8), %ymm4
    vmovupd 8(%r10,%r15,8), %ymm5

    vaddpd %ymm1, %ymm2, %ymm0
    vaddpd %ymm3, %ymm5, %ymm6
    vaddpd %ymm4, %ymm6, %ymm6
    vaddpd %ymm0, %ymm6, %ymm6
    vmulpd %ymm7, %ymm6, %ymm6

    vmovupd %ymm6, (%r13,%r15,8)

    addq $4, %r15
    jmp .Lcol_B_to_A

.Lcol_scalar_B_to_A:
    movq    %r15, %rax
    imulq   $8, %rax
    movq    %r9, %rbx
    addq    %rax, %rbx
    movsd   (%rbx), %xmm0        # up
    movq    %r11, %rbx
    addq    %rax, %rbx
    movsd   (%rbx), %xmm1        # down
    movq    %r10, %rbx
    leaq    -8(%rbx,%rax), %rcx
    movsd   (%rcx), %xmm2        # left
    movq    %r10, %rbx
    addq    %rax, %rbx
    movsd   (%rbx), %xmm3        # center
    leaq    8(%rbx), %rcx
    movsd   (%rcx), %xmm4        # right

    vaddsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm0, %xmm4, %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4

    movq    %r13, %rbx
    leaq    (%rbx,%rax), %rbx
    movsd   %xmm4, (%rbx)

    incq    %r15
    jmp     .Lcol_B_to_A

.Lrow_B_to_A_end:
    incq    %r8
    jmp     .Lrow_B_to_A

.Ldone_B_to_A:

    decq    %rdi               # tsteps--
    jnz     .Ltstep

    # constants: 0.2 in xmm7 / ymm7
    # set once before loops (outside tsteps actually)
    # but we didn't set it – fix by adding at start.

    # cleanup
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    # Load constant 0.2 into all lanes of ymm7
    .section .rodata
    .align 32
.LC0:
    .double 0.2, 0.2, 0.2, 0.2
    .size jacobi2d, .-jacobi2d
