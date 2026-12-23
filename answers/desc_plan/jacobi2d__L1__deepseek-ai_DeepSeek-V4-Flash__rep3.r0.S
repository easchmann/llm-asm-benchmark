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
    subq $8, %rsp          # align stack if needed (not really necessary, but safe)

    # Save arguments in callee-saved registers
    movq %rdi, %rbp        # tsteps
    movq %rsi, %rbx        # n
    movq %rdx, %r12        # A base
    movq %rcx, %r13        # B base

    # n-2 interior rows/cols, store in r14
    leaq -2(%rbx), %r14    # r14 = n-2

    # if n-2 <= 0, just return (shouldn't happen per spec, but safe)
    cmpq $0, %r14
    jle .Ldone

    # outer loop over tsteps
    xorl %r15d, %r15d      # use r15 as outer counter, but we need to preserve it? It's callee-saved, so we can use it.
    # We'll store tsteps in rbp and loop from 0 to rbp-1.

.Ltstep_loop:
    cmpq $0, %rbp
    jle .Ldone

    # ***** First pass: B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    # Loop i from 1 to n-2
    movq $1, %r8           # i = 1
.Lrow_loop_B:
    cmpq %r14, %r8
    jg .Lend_row_loop_B    # if i > n-2, done

    # Base addresses for this row
    # A row i:   rdx = A + i*n*8
    # B row i:   rcx = B + i*n*8
    # A row i-1: r10 = A + (i-1)*n*8
    # A row i+1: r11 = A + (i+1)*n*8
    movq %r12, %rdx
    movq %r13, %rcx
    imulq %rbx, %r8, %r9   # i*n
    leaq (%rdx,%r9,8), %rdx   # A + i*n*8
    leaq (%rcx,%r9,8), %rcx   # B + i*n*8
    leaq -8(%rdx), %r10    # A + (i-1)*n*8  (since i*n*8 - n*8)
    leaq 8(%rdx), %r11     # A + (i+1)*n*8

    # Column loop: j from 1 to n-2
    movq $1, %r9           # j = 1

    # Vector loop: process 4 columns at a time if possible
    # Number of vector iterations = (n-2)/4
    movq %r14, %rax        # rax = n-2
    shrq $2, %rax          # rax = (n-2)/4
    testq %rax, %rax
    je .Lscalar_loop_B

    # vector main loop
.Lvector_loop_B:
    # load A[i][j] .. A[i][j+3]
    vmovupd (%rdx,%r9,8), %ymm0   # center
    # load A[i][j-1] .. A[i][j+2]
    vmovupd -8(%rdx,%r9,8), %ymm1 # left
    # load A[i][j+1] .. A[i][j+4]
    vmovupd 8(%rdx,%r9,8), %ymm2  # right
    # load A[i-1][j] .. A[i-1][j+3]
    vmovupd (%r10,%r9,8), %ymm3   # up
    # load A[i+1][j] .. A[i+1][j+3]
    vmovupd (%r11,%r9,8), %ymm4   # down

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0

    # multiply by 0.2
    vmovapd .Lconst0_2(%rip), %ymm5
    vmulpd %ymm5, %ymm0, %ymm0

    # store to B[i][j]
    vmovupd %ymm0, (%rcx,%r9,8)

    addq $4, %r9
    decq %rax
    jne .Lvector_loop_B

.Lscalar_loop_B:
    # scalar remainder: for j from current j to n-2
    cmpq %r14, %r9
    jg .Lend_row_loop_B   # if j > n-2, done row

.Lscalar_inner_B:
    # compute B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
    movsd (%rdx,%r9,8), %xmm0    # center
    addsd -8(%rdx,%r9,8), %xmm0  # left
    addsd 8(%rdx,%r9,8), %xmm0   # right
    addsd (%r10,%r9,8), %xmm0    # up
    addsd (%r11,%r9,8), %xmm0    # down
    mulsd .Lconst0_2(%rip), %xmm0
    movsd %xmm0, (%rcx,%r9,8)

    incq %r9
    cmpq %r14, %r9
    jle .Lscalar_inner_B

.Lend_row_loop_B:
    incq %r8
    jmp .Lrow_loop_B

.Lend_row_loop_B_done:

    # ***** Second pass: A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
    movq $1, %r8           # i = 1
.Lrow_loop_A:
    cmpq %r14, %r8
    jg .Lend_row_loop_A

    # Base addresses
    movq %r13, %rdx        # B base (source)
    movq %r12, %rcx        # A base (dest)
    imulq %rbx, %r8, %r9   # i*n
    leaq (%rdx,%r9,8), %rdx   # B + i*n*8
    leaq (%rcx,%r9,8), %rcx   # A + i*n*8
    leaq -8(%rdx), %r10    # B + (i-1)*n*8
    leaq 8(%rdx), %r11     # B + (i+1)*n*8

    movq $1, %r9           # j = 1

    movq %r14, %rax
    shrq $2, %rax
    testq %rax, %rax
    je .Lscalar_loop_A

.Lvector_loop_A:
    vmovupd (%rdx,%r9,8), %ymm0   # center
    vmovupd -8(%rdx,%r9,8), %ymm1 # left
    vmovupd 8(%rdx,%r9,8), %ymm2  # right
    vmovupd (%r10,%r9,8), %ymm3   # up
    vmovupd (%r11,%r9,8), %ymm4   # down

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0

    vmovapd .Lconst0_2(%rip), %ymm5
    vmulpd %ymm5, %ymm0, %ymm0

    vmovupd %ymm0, (%rcx,%r9,8)

    addq $4, %r9
    decq %rax
    jne .Lvector_loop_A

.Lscalar_loop_A:
    cmpq %r14, %r9
    jg .Lend_row_loop_A

.Lscalar_inner_A:
    movsd (%rdx,%r9,8), %xmm0
    addsd -8(%rdx,%r9,8), %xmm0
    addsd 8(%rdx,%r9,8), %xmm0
    addsd (%r10,%r9,8), %xmm0
    addsd (%r11,%r9,8), %xmm0
    mulsd .Lconst0_2(%rip), %xmm0
    movsd %xmm0, (%rcx,%r9,8)

    incq %r9
    cmpq %r14, %r9
    jle .Lscalar_inner_A

.Lend_row_loop_A:
    incq %r8
    jmp .Lrow_loop_A

.Lend_row_loop_A_done:

    # Decrease tsteps and repeat
    decq %rbp
    jmp .Ltstep_loop

.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
    .align 32
.Lconst0_2:
    .double 0.2
    .double 0.2
    .double 0.2
    .double 0.2
    .size jacobi2d, .-jacobi2d
