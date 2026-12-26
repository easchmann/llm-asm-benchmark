.section .rodata
.align 32
.LC0p2:
    .quad 0x3FC999999999999A      # double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments (System V AMD64 ABI):
    # RDI = tsteps, RSI = n, RDX = A, RCX = B
    movq    %rdi, %r12            # r12 = tsteps
    movq    %rsi, %rbx            # rbx = n
    movq    %rdx, %r13            # r13 = A base
    movq    %rcx, %r14            # r14 = B base

    # Broadcast 0.2 to YMM15
    vmovq   .LC0p2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm15

    # Pointers for ping-pong: r15 = src base, rbp = dst base
    movq    %r13, %r15            # src = A
    movq    %r14, %rbp            # dst = B

    testq   %r12, %r12
    jz      .L_end_tsteps

.L_tstep_loop:
    # Row loop: i = 1 .. n-2
    movq    $1, %rax              # i = 1
    leaq    -1(%rbx), %r11        # r11 = n-1 (exclusive upper bound)

.L_row_loop:
    cmpq    %r11, %rax
    jge     .L_row_loop_end

    # Compute row pointers (byte offsets)
    # up_row    = src + (i-1)*n*8
    # mid_row   = src + i*n*8
    # down_row  = src + (i+1)*n*8
    # dst_row   = dst + i*n*8 + 8  (start at column 1)
    leaq    -1(%rax), %rsi        # i-1
    leaq    1(%rax), %rdi         # i+1
    movq    %rax, %rcx            # i

    imulq   %rbx, %rsi            # (i-1)*n
    imulq   %rbx, %rdi            # (i+1)*n
    imulq   %rbx, %rcx            # i*n

    shlq    $3, %rsi              # *8
    shlq    $3, %rdi
    shlq    $3, %rcx

    addq    %r15, %rsi            # src_up
    addq    %r15, %rdi            # src_down
    addq    %r15, %rcx            # src_mid

    leaq    (%rbp, %rcx), %r8     # dst_base + i*n*8
    addq    $8, %r8               # dst_row + 8 (column 1)

    # Vectorized column loop (4 doubles per iteration)
    # Number of interior columns = n-2
    movq    %rbx, %r9
    subq    $2, %r9               # r9 = n-2
    cmpq    $4, %r9
    jl      .L_scalar_loop        # skip vector loop if n-2 < 4

    movq    %r9, %r9
    shrq    $2, %r9               # r9 = vector iteration count
    testq   %r9, %r9
    jz      .L_scalar_loop

    xorq    %r10, %r10            # r10 = byte offset (0, 32, 64, ...)

.L_vec_loop:
    # Load 5-point stencil for 4 columns starting at j = 1 + 4*iter
    # up:    columns j..j+3   -> offset 8 + r10
    # down:  columns j..j+3   -> offset 8 + r10
    # left:  columns j-1..j+2 -> offset 0 + r10
    # center:columns j..j+3   -> offset 8 + r10
    # right: columns j+1..j+4 -> offset 16 + r10
    vmovupd 8(%rsi, %r10), %ymm0      # up
    vmovupd 8(%rdi, %r10), %ymm1      # down
    vmovupd   (%rcx, %r10), %ymm2     # mid_left
    vmovupd 8(%rcx, %r10), %ymm3      # mid_center
    vmovupd 16(%rcx, %r10), %ymm4     # mid_right

    vaddpd  %ymm1, %ymm0, %ymm0       # up + down
    vaddpd  %ymm3, %ymm2, %ymm2       # left + center
    vaddpd  %ymm4, %ymm2, %ymm2       # + right
    vaddpd  %ymm2, %ymm0, %ymm0       # total sum
    vmulpd  %ymm15, %ymm0, %ymm0      # * 0.2
    vmovupd %ymm0, (%r8, %r10)        # store to dst

    addq    $32, %r10                 # advance 4 doubles (32 bytes)
    decq    %r9
    jnz     .L_vec_loop

.L_scalar_loop:
    # Remainder columns (1 to 3)
    # r10 = byte offset of next column (multiple of 32)
    # Remaining count = (n-2) - r10/8
    movq    %rbx, %r9
    subq    $2, %r9                   # n-2
    movq    %r10, %r11
    shrq    $3, %r11                  # elements processed
    subq    %r11, %r9                 # remaining
    jz      .L_row_next

    # Convert base pointers to current element pointers
    leaq    (%rsi, %r10), %rsi        # up_ptr
    leaq    (%rcx, %r10), %rcx        # mid_ptr
    leaq    (%rdi, %r10), %rdi        # down_ptr
    leaq    (%r8, %r10), %r8          # dst_ptr

.L_scalar_inner:
    vmovsd  (%rsi), %xmm0             # up
    vmovsd  (%rdi), %xmm1             # down
    vmovsd  -8(%rcx), %xmm2           # mid_left
    vmovsd  (%rcx), %xmm3             # mid_center
    vmovsd  8(%rcx), %xmm4            # mid_right

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0      # *0.2 (low 64 bits of ymm15)
    vmovsd  %xmm0, (%r8)

    addq    $8, %rsi
    addq    $8, %rcx
    addq    $8, %rdi
    addq    $8, %r8
    decq    %r9
    jnz     .L_scalar_inner

.L_row_next:
    incq    %rax
    jmp     .L_row_loop

.L_row_loop_end:
    # Swap src and dst for next time step
    xchgq   %r15, %rbp
    decq    %r12
    jnz     .L_tstep_loop

.L_end_tsteps:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
