    .text
    .globl jacobi2d

# void jacobi2d(long tsteps, long n, double *A, double *B)
# Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B

jacobi2d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r13          # tsteps
    movq    %rsi, %r12          # n
    movq    %rdx, %r14          # A base
    movq    %rcx, %r15          # B base

    # If n <= 2, there are no interior elements, return
    cmpq    $2, %r12
    jle     .Lreturn

    # Compute row stride in bytes: n * 8
    leaq    (%r12,%r12,8), %rax    # This is wrong, need n*8
    # Actually: n*8 = n << 3
    movq    %r12, %rax
    shlq    $3, %rax               # rax = n * 8 = row_stride
    movq    %rax, %r11             # r11 = row_stride

    # Load 0.2 into xmm5 (broadcast)
    movsd   .Lconst_02(%rip), %xmm5
    # We'll use scalar for simplicity, but to use broadcast:
    vbroadcastsd .Lconst_02(%rip), %ymm5   # ymm5 = [0.2,0.2,0.2,0.2]

    # Set up constant for loop bounds: n-1 (last interior index + 1)
    leaq    -1(%r12), %rbx        # rbx = n-1 (used as row bound check)

.Louter_loop:
    # Check tsteps
    testq   %r13, %r13
    jle     .Lreturn

    # ============ Sweep A -> B ============
    # For i = 1 to n-2
    movq    $1, %rbx               # i = 1

.Lrow_loop_AB:
    cmpq    %rbx, %r12             # if i >= n, done
    jle     .Ldone_sweep_AB
    # Actually need i <= n-2, so i < n-1
    leaq    -1(%r12), %rax
    cmpq    %rax, %rbx
    jge     .Ldone_sweep_AB

    # Compute base pointers for row i of A and B
    # A_row = A + i * row_stride
    movq    %r14, %rax             # A base
    movq    %rbx, %rcx             # i
    imulq   %r11, %rcx             # i * row_stride
    addq    %rcx, %rax             # A_row = A + i*stride
    movq    %rax, %r8              # r8 = A_row

    # B_row = B + i * row_stride
    movq    %r15, %rax             # B base
    addq    %rcx, %rax             # B_row = B + i*stride
    movq    %rax, %r9              # r9 = B_row

    # Also compute A_row_up = A + (i-1)*stride, A_row_down = A + (i+1)*stride
    movq    %r14, %rax
    leaq    -1(%rbx), %rcx
    imulq   %r11, %rcx
    addq    %rcx, %rax             # A_up = A + (i-1)*stride
    movq    %rax, %r10             # r10 = A_up

    movq    %r14, %rax
    leaq    1(%rbx), %rcx
    imulq   %r11, %rcx
    addq    %rcx, %rax             # A_down = A + (i+1)*stride
    movq    %rax, %rsi             # rsi = A_down  (free to use)

    # Vector loop: for j=1; j <= n-3; j+=4
    # n-3 = n-3
    leaq    -3(%r12), %rdi         # rdi = n-3 (max j for vector)
    movq    $1, %rcx               # j = 1

.Lvector_loop_AB:
    cmpq    %rdi, %rcx
    jg      .Lscalar_loop_AB       # if j > n-3, go to scalar

    # Load 4 elements from A_row at j
    movq    %rcx, %rax
    shlq    $3, %rax               # j*8
    # A[i][j..j+3]
    vmovupd (%r8,%rax), %ymm0
    # A[i][j-1..j+2]  (left)
    vmovupd -8(%r8,%rax), %ymm1
    # A[i][j+1..j+4]  (right)
    vmovupd 8(%r8,%rax), %ymm2
    # A[i-1][j..j+3] (up)
    vmovupd (%r10,%rax), %ymm3
    # A[i+1][j..j+3] (down)
    vmovupd (%rsi,%rax), %ymm4

    # Sum them: ymm0 + ymm1 + ymm2 + ymm3 + ymm4
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    # Multiply by 0.2
    vmulpd  %ymm5, %ymm0, %ymm0

    # Store to B[i][j..j+3]
    vmovupd %ymm0, (%r9,%rax)

    # j += 4
    addq    $4, %rcx
    jmp     .Lvector_loop_AB

.Lscalar_loop_AB:
    # Scalar remainder: for j = rcx; j <= n-2; j++
    leaq    -2(%r12), %rdi         # rdi = n-2 (last interior)

.Lscalar_inner_AB:
    cmpq    %rdi, %rcx
    jg      .Lnext_row_AB

    # Compute scalar: B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i-1][j]+A[i+1][j])
    movq    %rcx, %rax
    shlq    $3, %rax               # j*8
    # A[i][j]
    movsd   (%r8,%rax), %xmm0
    # A[i][j-1]
    movsd   -8(%r8,%rax), %xmm1
    # A[i][j+1]
    movsd   8(%r8,%rax), %xmm2
    # A[i-1][j]
    movsd   (%r10,%rax), %xmm3
    # A[i+1][j]
    movsd   (%rsi,%rax), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    mulsd   %xmm5, %xmm0           # * 0.2 (but xmm5 is broadcast, use scalar)
    # Fix: load scalar 0.2
    movsd   .Lconst_02(%rip), %xmm1
    mulsd   %xmm1, %xmm0

    # Store to B[i][j]
    movsd   %xmm0, (%r9,%rax)

    incq    %rcx
    jmp     .Lscalar_inner_AB

.Lnext_row_AB:
    # Increment row
    incq    %rbx
    jmp     .Lrow_loop_AB

.Ldone_sweep_AB:

    # ============ Sweep B -> A ============
    # For i = 1 to n-2
    movq    $1, %rbx               # i = 1

.Lrow_loop_BA:
    # if i >= n-1, done
    leaq    -1(%r12), %rax
    cmpq    %rax, %rbx
    jge     .Ldone_sweep_BA

    # Compute base pointers for row i of A and B (swap roles)
    # B_row = B + i * stride
    movq    %r15, %rax
    movq    %rbx, %rcx
    imulq   %r11, %rcx
    addq    %rcx, %rax
    movq    %rax, %r8               # r8 = B_row (reading)

    # A_row = A + i * stride (writing)
    movq    %r14, %rax
    addq    %rcx, %rax
    movq    %rax, %r9               # r9 = A_row (writing)

    # B_up = B + (i-1)*stride
    movq    %r15, %rax
    leaq    -1(%rbx), %rcx
    imulq   %r11, %rcx
    addq    %rcx, %rax
    movq    %rax, %r10              # r10 = B_up

    # B_down = B + (i+1)*stride
    movq    %r15, %rax
    leaq    1(%rbx), %rcx
    imulq   %r11, %rcx
    addq    %rcx, %rax
    movq    %rax, %rsi              # rsi = B_down

    # Vector loop: for j=1; j <= n-3; j+=4
    leaq    -3(%r12), %rdi
    movq    $1, %rcx               # j = 1

.Lvector_loop_BA:
    cmpq    %rdi, %rcx
    jg      .Lscalar_loop_BA

    movq    %rcx, %rax
    shlq    $3, %rax                # j*8

    # B[i][j..j+3]
    vmovupd (%r8,%rax), %ymm0
    # B[i][j-1..j+2]
    vmovupd -8(%r8,%rax), %ymm1
    # B[i][j+1..j+4]
    vmovupd 8(%r8,%rax), %ymm2
    # B[i-1][j..j+3]
    vmovupd (%r10,%rax), %ymm3
    # B[i+1][j..j+3]
    vmovupd (%rsi,%rax), %ymm4

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0

    # Store to A[i][j..j+3]
    vmovupd %ymm0, (%r9,%rax)

    addq    $4, %rcx
    jmp     .Lvector_loop_BA

.Lscalar_loop_BA:
    leaq    -2(%r12), %rdi
.Lscalar_inner_BA:
    cmpq    %rdi, %rcx
    jg      .Lnext_row_BA

    movq    %rcx, %rax
    shlq    $3, %rax

    movsd   (%r8,%rax), %xmm0
    movsd   -8(%r8,%rax), %xmm1
    movsd   8(%r8,%rax), %xmm2
    movsd   (%r10,%rax), %xmm3
    movsd   (%rsi,%rax), %xmm4

    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm0
    addsd   %xmm4, %xmm0
    movsd   .Lconst_02(%rip), %xmm1
    mulsd   %xmm1, %xmm0

    movsd   %xmm0, (%r9,%rax)

    incq    %rcx
    jmp     .Lscalar_inner_BA

.Lnext_row_BA:
    incq    %rbx
    jmp     .Lrow_loop_BA

.Ldone_sweep_BA:

    # Decrement tsteps
    decq    %r13
    jmp     .Louter_loop

.Lreturn:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.section .rodata
.align 8
.Lconst_02:
    .double 0.2
