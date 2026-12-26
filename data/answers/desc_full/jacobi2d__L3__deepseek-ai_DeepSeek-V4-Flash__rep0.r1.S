    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

# Load 0.2 constant once at start
    .section .rodata
    .align 32
.LC0:
    .double 0.2, 0.2, 0.2, 0.2

    .text
jacobi2d:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp            # align stack

    # Load 0.2 constant into ymm7
    vmovupd .LC0(%rip), %ymm7

    # Save original n (since we'll need it later)
    movq %rsi, %r12          # r12 = n (original)

    # Main tsteps loop
.Ltstep_loop:
    # A -> B pass
    movq $1, %r8             # i = 1
.Lrow_A_to_B:
    # Check if i <= n-2 (i.e., i < n-1)
    movq %r12, %rax
    subq $1, %rax            # n-1
    cmpq %rax, %r8
    jge .Ldone_A_to_B        # if i >= n-1, skip (border row)

    # Compute pointers for this row
    # Aup = A + (i-1)*n
    movq %rdx, %r9
    movq %r8, %r10
    decq %r10
    imulq %r12, %r10
    addq %r10, %r9

    # Acur = A + i*n
    movq %rdx, %r10
    movq %r8, %r11
    imulq %r12, %r11
    addq %r11, %r10

    # Adown = A + (i+1)*n
    movq %rdx, %r11
    movq %r8, %r13
    incq %r13
    imulq %r12, %r13
    addq %r13, %r11

    # Bcur = B + i*n
    movq %rcx, %r13
    movq %r8, %r14
    imulq %r12, %r14
    addq %r14, %r13

    # Column loop: j = 1 to n-2
    movq $1, %r15            # j = 1
    # Determine last valid column index: n-2
    movq %r12, %rax
    subq $2, %rax            # n-2

.Lcol_A_to_B:
    cmpq %rax, %r15
    jg .Lrow_A_to_B_end      # if j > n-2, done with this row

    # Try vector path: process 4 columns at once
    # Check if j+3 <= n-2
    movq %r15, %r14
    addq $3, %r14
    cmpq %rax, %r14
    jg .Lcol_scalar_A_to_B

    # Vector path: process j, j+1, j+2, j+3
    vmovupd (%r9,%r15,8), %ymm1      # up: A[i-1][j..j+3]
    vmovupd (%r11,%r15,8), %ymm2      # down: A[i+1][j..j+3]
    vmovupd -8(%r10,%r15,8), %ymm3    # left: A[i][j-1..j+2]
    vmovupd (%r10,%r15,8), %ymm4      # center: A[i][j..j+3]
    vmovupd 8(%r10,%r15,8), %ymm5     # right: A[i][j+1..j+4]

    vaddpd %ymm1, %ymm2, %ymm0
    vaddpd %ymm3, %ymm5, %ymm6
    vaddpd %ymm4, %ymm6, %ymm6
    vaddpd %ymm0, %ymm6, %ymm6
    vmulpd %ymm7, %ymm6, %ymm6

    vmovupd %ymm6, (%r13,%r15,8)      # store to B[i][j..j+3]

    addq $4, %r15
    jmp .Lcol_A_to_B

.Lcol_scalar_A_to_B:
    # Scalar path for one column j
    movq %r15, %r14
    imulq $8, %r14
    # up
    movq %r9, %rbx
    addq %r14, %rbx
    movsd (%rbx), %xmm0
    # down
    movq %r11, %rbx
    addq %r14, %rbx
    movsd (%rbx), %xmm1
    # left
    movq %r10, %rbx
    leaq -8(%rbx,%r14), %rbx
    movsd (%rbx), %xmm2
    # center
    movq %r10, %rbx
    addq %r14, %rbx
    movsd (%rbx), %xmm3
    # right
    movq %r10, %rbx
    leaq 8(%rbx,%r14), %rbx
    movsd (%rbx), %xmm4

    vaddsd %xmm0, %xmm1, %xmm0
    vaddsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm0, %xmm4, %xmm4
    vmulsd %xmm7, %xmm4, %xmm4

    movq %r13, %rbx
    addq %r14, %rbx
    movsd %xmm4, (%rbx)

    incq %r15
    jmp .Lcol_A_to_B

.Lrow_A_to_B_end:
    incq %r8
    jmp .Lrow_A_to_B

.Ldone_A_to_B:

    # Now B -> A pass
    movq $1, %r8             # i = 1
.Lrow_B_to_A:
    # Check if i <= n-2
    movq %r12, %rax
    subq $1, %rax
    cmpq %rax, %r8
    jge .Ldone_B_to_A

    # Compute pointers: Bup, Bcur, Bdown, Acur
    # Bup = B + (i-1)*n
    movq %rcx, %r9
    movq %r8, %r10
    decq %r10
    imulq %r12, %r10
    addq %r10, %r9

    # Bcur = B + i*n
    movq %rcx, %r10
    movq %r8, %r11
    imulq %r12, %r11
    addq %r11, %r10

    # Bdown = B + (i+1)*n
    movq %rcx, %r11
    movq %r8, %r13
    incq %r13
    imulq %r12, %r13
    addq %r13, %r11

    # Acur = A + i*n
    movq %rdx, %r13
    movq %r8, %r14
    imulq %r12, %r14
    addq %r14, %r13

    # Column loop
    movq $1, %r15            # j = 1
    movq %r12, %rax
    subq $2, %rax            # n-2

.Lcol_B_to_A:
    cmpq %rax, %r15
    jg .Lrow_B_to_A_end

    # Try vector path
    movq %r15, %r14
    addq $3, %r14
    cmpq %rax, %r14
    jg .Lcol_scalar_B_to_A

    # Vector path
    vmovupd (%r9,%r15,8), %ymm1      # up: B[i-1][j..j+3]
    vmovupd (%r11,%r15,8), %ymm2      # down: B[i+1][j..j+3]
    vmovupd -8(%r10,%r15,8), %ymm3    # left: B[i][j-1..j+2]
    vmovupd (%r10,%r15,8), %ymm4      # center: B[i][j..j+3]
    vmovupd 8(%r10,%r15,8), %ymm5     # right: B[i][j+1..j+4]

    vaddpd %ymm1, %ymm2, %ymm0
    vaddpd %ymm3, %ymm5, %ymm6
    vaddpd %ymm4, %ymm6, %ymm6
    vaddpd %ymm0, %ymm6, %ymm6
    vmulpd %ymm7, %ymm6, %ymm6

    vmovupd %ymm6, (%r13,%r15,8)      # store to A[i][j..j+3]

    addq $4, %r15
    jmp .Lcol_B_to_A

.Lcol_scalar_B_to_A:
    movq %r15, %r14
    imulq $8, %r14
    # up
    movq %r9, %rbx
    addq %r14, %rbx
    movsd (%rbx), %xmm0
    # down
    movq %r11, %rbx
    addq %r14, %rbx
    movsd (%rbx), %xmm1
    # left
    movq %r10, %rbx
    leaq -8(%rbx,%r14), %rbx
    movsd (%rbx), %xmm2
    # center
    movq %r10, %rbx
    addq %r14, %rbx
    movsd (%rbx), %xmm3
    # right
    movq %r10, %rbx
    leaq 8(%rbx,%r14), %rbx
    movsd (%rbx), %xmm4

    vaddsd %xmm0, %xmm1, %xmm0
    vaddsd %xmm2, %xmm4, %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm0, %xmm4, %xmm4
    vmulsd %xmm7, %xmm4, %xmm4

    movq %r13, %rbx
    addq %r14, %rbx
    movsd %xmm4, (%rbx)

    incq %r15
    jmp .Lcol_B_to_A

.Lrow_B_to_A_end:
    incq %r8
    jmp .Lrow_B_to_A

.Ldone_B_to_A:

    decq %rdi               # tsteps--
    jnz .Ltstep_loop

    # Restore stack and return
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size jacobi2d, .-jacobi2d
