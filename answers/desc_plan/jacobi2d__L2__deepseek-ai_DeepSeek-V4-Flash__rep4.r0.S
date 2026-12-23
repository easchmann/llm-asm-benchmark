    .text
    .globl jacobi2d

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # align stack to 16 bytes (we pushed 5 regs = 40, need 48 total)

    # Save arguments into callee-saved registers
    movq    %rdi, %r14          # tsteps
    movq    %rsi, %rbx          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B

    # Compute row stride = n * 8
    imulq   $8, %rbx, %r15      # r15 = n*8 bytes

    # Early return if n < 3 (not strictly needed, but safe)
    cmpq    $3, %rbx
    jl      .Lreturn

    # Load the constant 0.2 into ymm0 (once, outside loops)
    # We'll use a memory operand for the constant
    leaq    .Lconst(%rip), %rax
    vbroadcastsd  (%rax), %ymm0

    # Outer loop over tsteps
    xorl    %eax, %eax          # step counter = 0
.Lstep_loop:
    cmpq    %r14, %rax
    jge     .Lreturn
    incq    %rax                # step = step+1 for counting

    # ============ PHASE 1: B = stencil(A) ============
    # Row loop: i = 1 .. n-2
    movq    $1, %r8             # i = 1
.Lrow_loop_B:
    cmpq    $2, %rbx            # n - 2 (since we want i <= n-2)
    leaq    -2(%rbx), %r9       # r9 = n-2
    cmpq    %r9, %r8
    jg      .Lphase_done_B

    # Compute row base pointers
    movq    %r12, %rdi          # base A pointer
    movq    %r13, %rsi          # base B pointer
    imulq   %r15, %r8, %r10     # r10 = i * row_stride
    addq    %r10, %rdi          # A_row = A + i*row_stride
    addq    %r10, %rsi          # B_row = B + i*row_stride
    addq    $8, %rdi            # skip column 0, start at j=1
    addq    $8, %rsi            # skip column 0 for dst too

    # Pointers for prev/next rows
    movq    %rdi, %r11          # up = A_row - row_stride
    subq    %r15, %r11
    movq    %rdi, %rcx          # down = A_row + row_stride
    addq    %r15, %rcx

    # Vector loop: process 4 columns per iteration (if possible)
    movq    $1, %r9             # j = 1
    movq    %rbx, %r10
    subq    $2, %r10            # nv = n-2 (max columns to process)
    sarq    $2, %r10            # num_vec = (n-2) / 4
    testq   %r10, %r10
    jle     .Lvector_done_B

.Lvector_loop_B:
    # Load center, left, right, up, down
    vmovupd (%rdi), %ymm1      # center
    vmovupd -8(%rdi), %ymm2    # left  (j-1)
    vmovupd 8(%rdi), %ymm3     # right (j+1)
    vmovupd (%r11), %ymm4      # up
    vmovupd (%rcx), %ymm5      # down

    # Sum: center + left + right + up + down
    vaddpd  %ymm2, %ymm1, %ymm6
    vaddpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmulpd  %ymm0, %ymm6, %ymm6  # multiply by 0.2
    vmovupd %ymm6, (%rsi)        # store to B

    # Advance pointers by 4 elements (32 bytes)
    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %r11
    addq    $32, %rcx
    addq    $4, %r9              # j += 4
    decq    %r10
    jnz     .Lvector_loop_B

.Lvector_done_B:
    # Scalar loop for leftover columns (j from current to n-2 inclusive)
    cmpq    $2, %rbx
    leaq    -2(%rbx), %r10      # n-2
    cmpq    %r10, %r9
    jg      .Lrow_done_B

.Lscalar_loop_B:
    # Load scalar values
    vmovsd  (%rdi), %xmm1       # center
    vmovsd  -8(%rdi), %xmm2     # left
    vmovsd  8(%rdi), %xmm3      # right
    vmovsd  (%r11), %xmm4       # up
    vmovsd  (%rcx), %xmm5       # down

    vaddsd  %xmm2, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmulsd  .Lconst(%rip), %xmm6, %xmm6
    vmovsd  %xmm6, (%rsi)       # store to B

    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %r11
    addq    $8, %rcx
    incq    %r9
    cmpq    %r10, %r9
    jle     .Lscalar_loop_B

.Lrow_done_B:
    incq    %r8                 # i++
    jmp     .Lrow_loop_B

.Lphase_done_B:

    # ============ PHASE 2: A = stencil(B) ============
    # Row loop: i = 1 .. n-2
    movq    $1, %r8             # i = 1
.Lrow_loop_A:
    leaq    -2(%rbx), %r9       # n-2
    cmpq    %r9, %r8
    jg      .Lphase_done_A

    # Compute row base pointers – now src=B, dst=A
    movq    %r13, %rdi          # base B pointer (source)
    movq    %r12, %rsi          # base A pointer (destination)
    imulq   %r15, %r8, %r10
    addq    %r10, %rdi          # B_row = B + i*row_stride
    addq    %r10, %rsi          # A_row = A + i*row_stride
    addq    $8, %rdi            # skip column 0
    addq    $8, %rsi

    # prev/next row pointers (relative to B, source)
    movq    %rdi, %r11
    subq    %r15, %r11          # up
    movq    %rdi, %rcx
    addq    %r15, %rcx          # down

    # Vector loop
    movq    $1, %r9             # j = 1
    movq    %rbx, %r10
    subq    $2, %r10
    sarq    $2, %r10            # num_vec = (n-2) / 4
    testq   %r10, %r10
    jle     .Lvector_done_A

.Lvector_loop_A:
    vmovupd (%rdi), %ymm1      # center (B)
    vmovupd -8(%rdi), %ymm2    # left
    vmovupd 8(%rdi), %ymm3     # right
    vmovupd (%r11), %ymm4      # up
    vmovupd (%rcx), %ymm5      # down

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
    vmovsd  (%rdi), %xmm1
    vmovsd  -8(%rdi), %xmm2
    vmovsd  8(%rdi), %xmm3
    vmovsd  (%r11), %xmm4
    vmovsd  (%rcx), %xmm5

    vaddsd  %xmm2, %xmm1, %xmm6
    vaddsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmulsd  .Lconst(%rip), %xmm6, %xmm6
    vmovsd  %xmm6, (%rsi)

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

    # Done with this step – loop back for next tstep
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
