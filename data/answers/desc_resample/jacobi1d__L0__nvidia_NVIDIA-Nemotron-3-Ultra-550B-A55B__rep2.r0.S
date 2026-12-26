.section .text
.global jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    # RDI = tsteps, RSI = n, RDX = A, RCX = B
    movq    %rdi, %r12          # tsteps
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # count = n - 2 (number of elements to update)
    movq    %r13, %rax
    subq    $2, %rax
    movq    %rax, %rbx          # rbx = count

    # Broadcast 1.0/3.0 to YMM0
    vmovsd  .LC1(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Outer loop over tsteps
.L_outer:
    # ---------- First inner loop: B = stencil(A) ----------
    # Vector loop for B from A
    movq    %rbx, %rax
    shrq    $2, %rax            # rax = count_vec = count / 4
    testq   %rax, %rax
    jz      .L_scalar_B

    xorq    %rdi, %rdi          # byte offset for A (starts at 0 for A[0])

.L_vec_B:
    # Load A[i-1..i+2], A[i..i+3], A[i+1..i+4]
    vmovupd (%r14, %rdi), %ymm1
    vmovupd 8(%r14, %rdi), %ymm2
    vmovupd 16(%r14, %rdi), %ymm3

    # Sum three vectors
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1

    # Multiply by 1/3
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store to B[i..i+3]
    vmovupd %ymm1, (%r15, %rdi)

    addq    $32, %rdi           # advance by 4 doubles (32 bytes)
    decq    %rax
    jnz     .L_vec_B

    # Scalar tail for B
.L_scalar_B:
    movq    %rbx, %rax
    andq    $3, %rax            # rax = remaining elements (count % 4)
    testq   %rax, %rax
    jz      .L_done_B

    movq    %rax, %rsi          # loop counter
    # rdi currently holds offset = vec_count * 32
    # A_ptr = A + rdi (points to A[i-1])
    # B_ptr = B + rdi + 8 (points to B[i])
    leaq    (%r14, %rdi), %r8   # A_ptr
    leaq    8(%r15, %rdi), %r9  # B_ptr

.L_scalar_B_loop:
    vmovsd  (%r8), %xmm1        # A[i-1]
    vmovsd  8(%r8), %xmm2       # A[i]
    vmovsd  16(%r8), %xmm3      # A[i+1]
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)        # B[i]

    addq    $8, %r8
    addq    $8, %r9
    decq    %rsi
    jnz     .L_scalar_B_loop

.L_done_B:
    # ---------- Second inner loop: A = stencil(B) ----------
    xorq    %rdi, %rdi          # reset byte offset

    # Vector loop for A from B
    movq    %rbx, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .L_scalar_A

.L_vec_A:
    vmovupd (%r15, %rdi), %ymm1
    vmovupd 8(%r15, %rdi), %ymm2
    vmovupd 16(%r15, %rdi), %ymm3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14, %rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     .L_vec_A

    # Scalar tail for A
.L_scalar_A:
    movq    %rbx, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .L_done_A

    movq    %rax, %rsi
    # B_ptr = B + rdi (points to B[i-1])
    # A_ptr = A + rdi + 8 (points to A[i])
    leaq    (%r15, %rdi), %r8   # B_ptr
    leaq    8(%r14, %rdi), %r9  # A_ptr

.L_scalar_A_loop:
    vmovsd  (%r8), %xmm1
    vmovsd  8(%r8), %xmm2
    vmovsd  16(%r8), %xmm3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9)
    addq    $8, %r8
    addq    $8, %r9
    decq    %rsi
    jnz     .L_scalar_A_loop

.L_done_A:
    # Decrement tsteps and repeat
    decq    %r12
    jnz     .L_outer

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d

.section .rodata
.align 8
.LC1:
    .quad 0x3FD5555555555555    # 1.0/3.0 as double
