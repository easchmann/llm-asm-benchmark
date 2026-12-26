    .text
    .globl jacobi2d

# void jacobi2d(long tsteps, long n, double *A, double *B)
# Arguments:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B

jacobi2d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # Align stack to 16 bytes (5 pushes = 40, +8 = 48)

    # Save arguments
    movq    %rdi, %r14          # tsteps
    movq    %rsi, %rbx          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B

    # Compute row stride in bytes: n * 8
    imulq   $8, %rbx, %r15

    # Early exit if n < 3
    cmpq    $3, %rbx
    jl      .Lreturn

    # Load constant 0.2
    leaq    .Lconst(%rip), %rax
    vbroadcastsd (%rax), %ymm0

    # Outer loop over tsteps
    xorl    %eax, %eax          # step counter = 0
.Lstep_loop:
    cmpq    %r14, %rax
    jge     .Lreturn
    incq    %rax

    # ============ PHASE 1: B = stencil(A) ============
    # Row loop: i = 1 to n-2
    movq    $1, %r8             # i = 1
.Lrow_loop_B:
    leaq    -2(%rbx), %r9       # r9 = n-2
    cmpq    %r9, %r8
    jg      .Lphase_done_B

    # Compute row base pointers
    # A_row = A + i * row_stride, starting at column 1
    movq    %r12, %rdi          # A base
    movq    %r13, %rsi          # B base
    imulq   %r15, %r8, %r10     # i * row_stride
    addq    %r10, %rdi          # A + i*row_stride
    addq    %r10, %rsi          # B + i*row_stride
    addq    $8, %rdi            # Start at column 1
    addq    $8, %rsi            # Start at column 1 for output

    # prev/next row pointers
    movq    %rdi, %r11          # up row
    subq    %r15, %r11
    movq    %rdi, %rcx          # down row
    addq    %r15, %rcx

    # Vector loop: process 4 elements at a time
    movq    $1, %r9             # j = 1 (column index)
    leaq    -2(%rbx), %r10      # n-2
    sarq    $2, %r10            # num_vec = (n-2)/4
    testq   %r10, %r10
    jle     .Lvector_done_B

.Lvector_loop_B:
    # Load center, left, right, up, down
    vmovupd (%rdi), %ymm1       # center
    vmovupd -8(%rdi), %ymm2     # left (j-1)
    vmovupd 8(%rdi), %ymm3      # right (j+1)
    vmovupd (%r11), %ymm4       # up
    vmovupd (%rcx), %ymm5       # down

    # Compute sum: center + left + right + up + down
    vaddpd  %ymm2, %ymm1, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6  # multiply by 0.2
    vmovupd %ymm6, (%rsi)        # store to B

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %r11
    addq    $32, %rcx
    addq    $4, %r9              # j += 4
    decq    %r10
    jnz     .Lvector_loop_B

.Lvector_done_B:
    # Scalar leftover: process remaining columns
    leaq    -2(%rbx), %r10       # n-2
    cmpq    %r10, %r9
    jg      .Lrow_done_B

.Lscalar_loop_B:
    movsd   (%rdi), %xmm1        # center
    movsd   -8(%rdi), %xmm2      # left
    movsd   8(%rdi), %xmm3       # right
    movsd   (%r11), %xmm4        # up
    movsd   (%rcx), %xmm5        # down

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   .Lconst(%rip), %xmm1
    movsd   %xmm1, (%rsi)        # store to B

    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %r11
    addq    $8, %rcx
    incq    %r9
    cmpq    %r10, %r9
    jle     .Lscalar_loop_B

.Lrow_done_B:
    incq    %r8
    jmp     .Lrow_loop_B

.Lphase_done_B:

    # ============ PHASE 2: A = stencil(B) ============
    # Row loop: i = 1 to n-2
    movq    $1, %r8             # i = 1
.Lrow_loop_A:
    leaq    -2(%rbx), %r9       # n-2
    cmpq    %r9, %r8
    jg      .Lphase_done_A

    # Compute row base pointers: src = B, dst = A
    movq    %r13, %rdi          # B base (source)
    movq    %r12, %rsi          # A base (destination)
    imulq   %r15, %r8, %r10     # i * row_stride
    addq    %r10, %rdi          # B + i*row_stride
    addq    %r10, %rsi          # A + i*row_stride
    addq    $8, %rdi            # Start at column 1
    addq    $8, %rsi            # Start at column 1 for output

    # prev/next row pointers
    movq    %rdi, %r11          # up row
    subq    %r15, %r11
    movq    %rdi, %rcx          # down row
    addq    %r15, %rcx

    # Vector loop
    movq    $1, %r9             # j = 1
    leaq    -2(%rbx), %r10      # n-2
    sarq    $2, %r10            # num_vec = (n-2)/4
    testq   %r10, %r10
    jle     .Lvector_done_A

.Lvector_loop_A:
    vmovupd (%rdi), %ymm1       # center (B)
    vmovupd -8(%rdi), %ymm2     # left
    vmovupd 8(%rdi), %ymm3      # right
    vmovupd (%r11), %ymm4       # up
    vmovupd (%rcx), %ymm5       # down

    vaddpd  %ymm2, %ymm1, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6
    vmovupd %ymm6, (%rsi)       # store to A

    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %r11
    addq    $32, %rcx
    addq    $4, %r9
    decq    %r10
    jnz     .Lvector_loop_A

.Lvector_done_A:
    # Scalar leftover
    leaq    -2(%rbx), %r10      # n-2
    cmpq    %r10, %r9
    jg      .Lrow_done_A

.Lscalar_loop_A:
    movsd   (%rdi), %xmm1        # center
    movsd   -8(%rdi), %xmm2      # left
    movsd   8(%rdi), %xmm3       # right
    movsd   (%r11), %xmm4        # up
    movsd   (%rcx), %xmm5        # down

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    mulsd   .Lconst(%rip), %xmm1
    movsd   %xmm1, (%rsi)        # store to A

    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %r11
    addq    $8, %rcx
    incq    %r9
    cmpq    %r10, %r9
    jle     .Lscalar_loop_A

.Lrow_done_A:
    incq    %r8
    jmp     .Lrow_loop_A

.Lphase_done_A:
    jmp     .Lstep_loop

.Lreturn:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align 8
.Lconst:
    .double 0.2
