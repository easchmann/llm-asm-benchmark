# x86-64 Linux, System V ABI
# void jacobi2d(long tsteps, long n, double *A, double *B)
# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

.text
.globl jacobi2d
.type jacobi2d, @function

# 0.2 as double: 0x3FC999999999999A
.set  DOUBLE_0_2, 0x3FC999999999999A

jacobi2d:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # Load arguments
    movq    %rdi, %r12       # tsteps
    movq    %rsi, %r13       # n
    movq    %rdx, %r14       # A
    movq    %rcx, %r15       # B

    # row stride in bytes = n * 8
    movq    %r13, %r8
    shlq    $3, %r8          # r8 = n * 8

    # Load 0.2 into %xmm0
    movabs  $DOUBLE_0_2, %rax
    movq    %rax, -8(%rbp)
    movd    -8(%rbp), %xmm0

    # If tsteps <= 0, return (but spec says tsteps >= 1)
    cmpq    $0, %r12
    jle     .Ldone

    # Time loop
.Ltime_loop:
    # ---- Sweep 1: B[i,j] = 0.2 * (A[i,j] + A[i,j-1] + A[i,j+1] + A[i+1,j] + A[i-1,j]) ----
    # i from 1 to n-2
    movq    $1, %rax
    movq    %r13, %rbx
    decq    %rbx             # rbx = n-1 (i < n-1, i.e., i in [1, n-2])
    cmpq    %rbx, %rax
    jae     .Lend_sweep1

.Li_sweep1:
    # i = %rax
    # Compute row pointers:
    # A_i   = A + i*stride
    # B_i   = B + i*stride
    # A_i-1 = A_i - stride
    # A_i+1 = A_i + stride

    movq    %rax, %r9
    imulq   %r8, %r9         # r9 = i * stride
    addq    %r14, %r9        # r9 = A_i

    # B_i
    movq    %rax, %r10
    imulq   %r8, %r10
    addq    %r15, %r10       # r10 = B_i

    # j from 1 to n-2
    movq    $1, %r11
    movq    %r13, %rbx
    decq    %rbx             # n-1
    cmpq    %rbx, %r11
    jae     .Lnext_i_sweep1

.Lj_sweep1:
    # j = %r11
    # center = A_i + j*8
    movq    %r11, %rax
    shlq    $3, %rax         # rax = j * 8
    lea     (%r9,%rax), %r11 # r11 = A[i,j] address (center)

    # Load A[i,j], A[i,j-1], A[i,j+1], A[i-1,j], A[i+1,j]
    movsd   0(%r11), %xmm2
    lea     -8(%r11), %rax
    movsd   0(%rax), %xmm3
    lea     8(%r11), %rax
    movsd   0(%rax), %xmm4

    # A[i-1,j] = A_i - stride + j*8
    # j*8 was in rax before we used it for A[i,j+1], so recompute or save
    # A[i-1,j] addr = %r9 - %r8 + j*8
    # We need j*8 again. Let me save it.
    # Actually, let me just compute: the offset from center for up is -stride
    # center = A_i + j*8, so up = center - stride
    # But center is %r11, so up = %r11 - %r8
    lea     -8(%r11), %rax   # Wait, that's -8, not -stride
    # Hmm, -8 is for j-1. For i-1, it's -stride.
    # up addr = %r11 - %r8
    # down addr = %r11 + %r8

    # Let me reload: I overwrote rax. Let me just use r11 (center) directly.
    # A[i-1,j] = center - stride
    # A[i+1,j] = center + stride

    # I already have %xmm2 = A[i,j]
    # %xmm3 = A[i,j-1]  (loaded from center-8)
    # %xmm4 = A[i,j+1]  (loaded from center+8)
    # Now load up and down:
    # up = center - stride
    lea     -8(%r11), %rax   # No! stride is %r8, not 8.
    # I need to subtract %r8 from %r11.
    # lea with a register offset isn't straightforward. Use sub.

    # Let me just compute addresses with arithmetic:
    movq    %r11, %rax
    subq    %r8, %rax        # rax = A[i-1,j] addr
    movsd   0(%rax), %xmm5   # A[i-1,j]

    movq    %r11, %rax
    addq    %r8, %rax        # rax = A[i+1,j] addr
    movsd   0(%rax), %xmm6   # A[i+1,j]

    # Sum: A[i,j] + A[i,j-1] + A[i,j+1] + A[i-1,j] + A[i+1,j]
    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2

    # Multiply by 0.2
    mulsd   %xmm0, %xmm2

    # Store to B[i,j] = B_i + j*8 = %r10 + j*8
    # j*8: we have it? Let me recompute or save.
    # B[i,j] addr = %r10 + j*8
    # We can compute: since B_i and A_i have same i, and j*8 offset is same:
    # B[i,j] = B_i + (center - A_i) = %r10 + (%r11 - %r9)
    # Or just: movq %r11 offset... let me just use:
    # The offset j*8 = %r11 - %r9
    # B[i,j] = %r10 + (%r11 - %r9)
    # Let me compute:
    movq    %r11, %rax
    subq    %r9, %rax        # rax = j*8
    addq    %r10, %rax       # rax = B[i,j] addr
    movsd   %xmm2, 0(%rax)

    # Increment j
    incq    %r11
    movq    %r13, %rbx
    decq    %rbx
    cmpq    %rbx, %r11
    jb      .Lj_sweep1

.Lnext_i_sweep1:
    incq    %rax             # i++
    movq    %r13, %rbx
    decq    %rbx
    cmpq    %rbx, %rax
    jb      .Li_sweep1

.Lend_sweep1:
    # ---- Sweep 2: A[i,j] = 0.2 * (B[i,j] + B[i,j-1] + B[i,j+1] + B[i+1,j] + B[i-1,j]) ----
    movq    $1, %rax
    movq    %r13, %rbx
    decq    %rbx
    cmpq    %rbx, %rax
    jae     .Lend_sweep2

.Li_sweep2:
    # i = %rax
    movq    %rax, %r9
    imulq   %r8, %r9
    addq    %r15, %r9        # r9 = B_i

    movq    %rax, %r10
    imulq   %r8, %r10
    addq    %r14, %r10       # r10 = A_i

    movq    $1, %r11
    movq    %r13, %rbx
    decq    %rbx
    cmpq    %rbx, %r11
    jae     .Lnext_i_sweep2

.Lj_sweep2:
    # j = %r11
    movq    %r11, %rax
    shlq    $3, %rax
    lea     (%r9,%rax), %r11 # r11 = B[i,j] center

    movsd   0(%r11), %xmm2
    lea     -8(%r11), %rax
    movsd   0(%rax), %xmm3
    lea     8(%r11), %rax
    movsd   0(%rax), %xmm4

    movq    %r11, %rax
    subq    %r8, %rax
    movsd   0(%rax), %xmm5

    movq    %r11, %rax
    addq    %r8, %rax
    movsd   0(%rax), %xmm6

    addsd   %xmm3, %xmm2
    addsd   %xmm4, %xmm2
    addsd   %xmm5, %xmm2
    addsd   %xmm6, %xmm2
    mulsd   %xmm0, %xmm2

    movq    %r11, %rax
    subq    %r9, %rax
    addq    %r10, %rax
    movsd   %xmm2, 0(%rax)

    incq    %r11
    movq    %r13, %rbx
    decq    %rbx
    cmpq    %rbx, %r11
    jb      .Lj_sweep2

.Lnext_i_sweep2:
    incq    %rax
    movq    %r13, %rbx
    decq    %rbx
    cmpq    %rbx, %rax
    jb      .Li_sweep2

.Lend_sweep2:
    # Decrement tsteps and loop
    decq    %r12
    cmpq    $0, %r12
    jg      .Ltime_loop

.Ldone:
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.size jacobi2d, .-jacobi2d
