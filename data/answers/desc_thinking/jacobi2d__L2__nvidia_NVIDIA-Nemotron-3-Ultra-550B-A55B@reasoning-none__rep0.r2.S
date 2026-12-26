.text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12        # tsteps
    movq    %rsi, %r13        # n
    movq    %rdx, %r14        # A
    movq    %rcx, %r15        # B

    # row_stride = n * 8 (bytes per row)
    movq    %r13, %rax
    shlq    $3, %rax
    movq    %rax, %r8         # r8 = row_stride

    # Precompute constant 0.2 in ymm1 (4 doubles)
    movabsq $0x3FC999999999999A, %rax
    vmovq   %rax, %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Precompute vector loop limit: max j for vector start is n-5 (since j+3 <= n-2)
    movq    %r13, %rbx
    subq    $5, %rbx          # rbx = n-5

    testq   %r12, %r12
    jle     .Lend

.Ltstep_loop:
    # ---------------------------------------------------------
    # First half-step: B = 0.2 * (A + left + right + up + down)
    # ---------------------------------------------------------
    movq    $1, %r9           # i = 1
.Lrow_loop1:
    cmpq    %r13, %r9
    jge     .Lrow_loop1_end
    leaq    -1(%r13), %rax
    cmpq    %rax, %r9
    jge     .Lrow_loop1_end

    # Base pointers for current row i in A and B
    movq    %r9, %rax
    imulq   %r8, %rax         # i * row_stride
    leaq    (%r14,%rax), %r10 # r10 = A + i*row_stride
    leaq    (%r15,%rax), %r11 # r11 = B + i*row_stride

    # Base pointers for up (i-1) and down (i+1) rows in A
    movq    %r9, %rax
    decq    %rax
    imulq   %r8, %rax
    leaq    (%r14,%rax), %rsi # rsi = A + (i-1)*row_stride

    movq    %r9, %rax
    incq    %rax
    imulq   %r8, %rax
    leaq    (%r14,%rax), %rdi # rdi = A + (i+1)*row_stride

    # Vectorized inner loop (j = 1 .. n-5, step 4)
    movq    $1, %rcx          # j = 1
    cmpq    %rbx, %rcx
    jg      .Lscalar_loop1

.Lvec_loop1:
    # rcx = j
    movq    %rcx, %rax
    shlq    $3, %rax          # rax = j*8 (byte offset)

    # Load center, left, right, up, down (each 4 doubles)
    vmovupd (%r10,%rax), %ymm2        # center A[i][j..j+3]
    vmovupd -8(%r10,%rax), %ymm3      # left   A[i][j-1..j+2]
    vmovupd 8(%r10,%rax), %ymm4       # right  A[i][j+1..j+4]
    vmovupd (%rsi,%rax), %ymm5        # up     A[i-1][j..j+3]
    vmovupd (%rdi,%rax), %ymm6        # down   A[i+1][j..j+3]

    # sum = center + left + right + up + down
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm6, %ymm2, %ymm2

    # multiply by 0.2
    vmulpd  %ymm1, %ymm2, %ymm2

    # store to B[i][j..j+3]
    vmovupd %ymm2, (%r11,%rax)

    addq    $4, %rcx
    cmpq    %rbx, %rcx
    jle     .Lvec_loop1

    # Scalar remainder (j = rcx .. n-2)
.Lscalar_loop1:
    cmpq    %r13, %rcx
    jge     .Lrow_loop1_next
    leaq    -1(%r13), %rax
    cmpq    %rax, %rcx
    jge     .Lrow_loop1_next

    # Compute scalar stencil
    movq    %rcx, %rax
    shlq    $3, %rax              # j*8
    vmovsd  (%r10,%rax), %xmm2    # center
    vmovsd  -8(%r10,%rax), %xmm3  # left
    vmovsd  8(%r10,%rax), %xmm4   # right
    vmovsd  (%rsi,%rax), %xmm5    # up
    vmovsd  (%rdi,%rax), %xmm6    # down

    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm6, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax)

    incq    %rcx
    jmp     .Lscalar_loop1

.Lrow_loop1_next:
    incq    %r9
    jmp     .Lrow_loop1

.Lrow_loop1_end:
    # ---------------------------------------------------------
    # Second half-step: A = 0.2 * (B + left + right + up + down)
    # ---------------------------------------------------------
    movq    $1, %r9           # i = 1
.Lrow_loop2:
    cmpq    %r13, %r9
    jge     .Lrow_loop2_end
    leaq    -1(%r13), %rax
    cmpq    %rax, %r9
    jge     .Lrow_loop2_end

    # Base pointers for current row i in B and A
    movq    %r9, %rax
    imulq   %r8, %rax
    leaq    (%r15,%rax), %r10 # r10 = B + i*row_stride
    leaq    (%r14,%rax), %r11 # r11 = A + i*row_stride

    # Base pointers for up (i-1) and down (i+1) rows in B
    movq    %r9, %rax
    decq    %rax
    imulq   %r8, %rax
    leaq    (%r15,%rax), %rsi # rsi = B + (i-1)*row_stride

    movq    %r9, %rax
    incq    %rax
    imulq   %r8, %rax
    leaq    (%r15,%rax), %rdi # rdi = B + (i+1)*row_stride

    # Vectorized inner loop
    movq    $1, %rcx
    cmpq    %rbx, %rcx
    jg      .Lscalar_loop2

.Lvec_loop2:
    movq    %rcx, %rax
    shlq    $3, %rax

    vmovupd (%r10,%rax), %ymm2
    vmovupd -8(%r10,%rax), %ymm3
    vmovupd 8(%r10,%rax), %ymm4
    vmovupd (%rsi,%rax), %ymm5
    vmovupd (%rdi,%rax), %ymm6

    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm2, %ymm2
    vaddpd  %ymm6, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax)

    addq    $4, %rcx
    cmpq    %rbx, %rcx
    jle     .Lvec_loop2

.Lscalar_loop2:
    cmpq    %r13, %rcx
    jge     .Lrow_loop2_next
    leaq    -1(%r13), %rax
    cmpq    %rax, %rcx
    jge     .Lrow_loop2_next

    movq    %rcx, %rax
    shlq    $3, %rax
    vmovsd  (%r10,%rax), %xmm2
    vmovsd  -8(%r10,%rax), %xmm3
    vmovsd  8(%r10,%rax), %xmm4
    vmovsd  (%rsi,%rax), %xmm5
    vmovsd  (%rdi,%rax), %xmm6

    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm5, %xmm2, %xmm2
    vaddsd  %xmm6, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax)

    incq    %rcx
    jmp     .Lscalar_loop2

.Lrow_loop2_next:
    incq    %r9
    jmp     .Lrow_loop2

.Lrow_loop2_end:
    decq    %r12
    jnz     .Ltstep_loop

.Lend:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size jacobi2d, .-jacobi2d
