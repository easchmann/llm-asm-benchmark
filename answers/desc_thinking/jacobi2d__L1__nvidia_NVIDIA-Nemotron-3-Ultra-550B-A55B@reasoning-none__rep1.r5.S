.section .text
.align 16
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8           # tsteps
    movq    %rsi, %r9           # n
    movq    %rdx, %r10          # A
    movq    %rcx, %r11          # B

    testq   %r8, %r8
    jle     .Lreturn

    # n_bytes = n * 8
    movq    %r9, %rax
    shlq    $3, %rax
    movq    %rax, %r12          # save n_bytes

    vbroadcastsd .LC0(%rip), %ymm15   # 0.2 in all 4 lanes

    movq    %r8, %r13           # outer loop counter (tsteps)
.outer_loop:
    # -----------------------
    # Kernel 1: B <- 0.2 * (A + neighbors)
    # -----------------------
    movq    $1, %r14            # i = 1
.i_loop1:
    movq    %r9, %rax
    subq    $1, %rax            # n-1
    cmpq    %rax, %r14
    jge     .i_loop1_end        # i >= n-1

    # Base pointers for row i
    imulq   %r12, %r14, %rax
    movq    %r10, %rbx
    addq    %rax, %rbx          # &A[i][0]
    movq    %r11, %rbp
    addq    %rax, %rbp          # &B[i][0]

    # Row i-1
    movq    %r14, %rax
    decq    %rax
    imulq   %r12, %rax, %rax
    movq    %r10, %r15
    addq    %rax, %r15          # &A[i-1][0]

    # Row i+1
    movq    %r14, %rax
    incq    %rax
    imulq   %r12, %rax, %rax
    movq    %r10, %rdi
    addq    %rax, %rdi          # &A[i+1][0]

    movq    $1, %rax            # j = 1
    movq    %r9, %rcx
    subq    $5, %rcx            # n-5
    cmpq    %rax, %rcx
    jl      .scalar_loop1_entry

.vector_loop1:
    vmovupd (%rbx,%rax,8), %ymm0       # A[i][j..j+3]
    vaddpd  -8(%rbx,%rax,8), %ymm0, %ymm0   # + A[i][j-1..j+2]
    vaddpd  8(%rbx,%rax,8), %ymm0, %ymm0    # + A[i][j+1..j+4]
    vaddpd  (%r15,%rax,8), %ymm0, %ymm0     # + A[i-1][j..j+3]
    vaddpd  (%rdi,%rax,8), %ymm0, %ymm0     # + A[i+1][j..j+3]
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%rax,8)           # B[i][j..j+3]

    addq    $4, %rax
    cmpq    %rcx, %rax
    jle     .vector_loop1

.scalar_loop1_entry:
    movq    %r9, %rcx
    subq    $1, %rcx            # n-1
.scalar_loop1:
    cmpq    %rcx, %rax
    jge     .next_i1

    vmovsd  (%rbx,%rax,8), %xmm0
    vaddsd  -8(%rbx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rbx,%rax,8), %xmm0, %xmm0
    vaddsd  (%r15,%rax,8), %xmm0, %xmm0
    vaddsd  (%rdi,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%rax,8)

    incq    %rax
    jmp     .scalar_loop1

.next_i1:
    incq    %r14
    jmp     .i_loop1

.i_loop1_end:

    # -----------------------
    # Kernel 2: A <- 0.2 * (B + neighbors)
    # -----------------------
    movq    $1, %r14            # i = 1
.i_loop2:
    movq    %r9, %rax
    subq    $1, %rax            # n-1
    cmpq    %rax, %r14
    jge     .i_loop2_end

    imulq   %r12, %r14, %rax
    movq    %r11, %rbx
    addq    %rax, %rbx          # &B[i][0]
    movq    %r10, %rbp
    addq    %rax, %rbp          # &A[i][0]

    # Row i-1 of B
    movq    %r14, %rax
    decq    %rax
    imulq   %r12, %rax, %rax
    movq    %r11, %r15
    addq    %rax, %r15          # &B[i-1][0]

    # Row i+1 of B
    movq    %r14, %rax
    incq    %rax
    imulq   %r12, %rax, %rax
    movq    %r11, %rdi
    addq    %rax, %rdi          # &B[i+1][0]

    movq    $1, %rax            # j = 1
    movq    %r9, %rcx
    subq    $5, %rcx            # n-5
    cmpq    %rax, %rcx
    jl      .scalar_loop2_entry

.vector_loop2:
    vmovupd (%rbx,%rax,8), %ymm0
    vaddpd  -8(%rbx,%rax,8), %ymm0, %ymm0
    vaddpd  8(%rbx,%rax,8), %ymm0, %ymm0
    vaddpd  (%r15,%rax,8), %ymm0, %ymm0
    vaddpd  (%rdi,%rax,8), %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rbp,%rax,8)

    addq    $4, %rax
    cmpq    %rcx, %rax
    jle     .vector_loop2

.scalar_loop2_entry:
    movq    %r9, %rcx
    subq    $1, %rcx            # n-1
.scalar_loop2:
    cmpq    %rcx, %rax
    jge     .next_i2

    vmovsd  (%rbx,%rax,8), %xmm0
    vaddsd  -8(%rbx,%rax,8), %xmm0, %xmm0
    vaddsd  8(%rbx,%rax,8), %xmm0, %xmm0
    vaddsd  (%r15,%rax,8), %xmm0, %xmm0
    vaddsd  (%rdi,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%rax,8)

    incq    %rax
    jmp     .scalar_loop2

.next_i2:
    incq    %r14
    jmp     .i_loop2

.i_loop2_end:

    decq    %r13
    jne     .outer_loop

.Lreturn:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 32
.LC0:
    .double 0.2

.size jacobi2d, .-jacobi2d

# Local variables for .size calculation
.set _jacobi2d_size, .-jacobi2d
.size jacobi2d, _jacobi2d_size
