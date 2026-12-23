.file "jacobi2d.S"
.text
.p2align 4
.globl jacobi2d
.type jacobi2d, @function

.Lconst_02:
    .double 0.2

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r16

    # Inputs:
    # %rdi: tsteps
    # %rsi: n
    # %rdx: A
    # %rcx: B

    movq    %rdi, %r12        # r12 = tsteps remaining
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A ptr
    movq    %rcx, %r15        # r15 = B ptr

    # Precompute row stride in bytes: n * 8
    movq    %r13, %r16
    shlq    $3, %r16          # r16 = n * 8

    # Check if tsteps <= 0
    cmpq    $0, %r12
    jle     .Ldone

    # Load constant 0.2 into ymm0
    vmovsd  .Lconst_02(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = [0.2, 0.2, ..., 0.2]

.Louter_loop:
    # Phase 1: Update B from A
    # src = A (r14), dst = B (r15)
    movq    %r15, %rdi        # dst
    movq    %r14, %rsi        # src
    call    .Ljacobi_update

    # Phase 2: Update A from B
    # src = B (r15), dst = A (r14)
    movq    %r14, %rdi        # dst
    movq    %r15, %rsi        # src
    call    .Ljacobi_update

    decq    %r12
    jne     .Louter_loop

.Ldone:
    popq    %r16
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

# Helper: Jacobi update from src (in %rsi) to dst (in %rdi)
# Clobbers: %rax, %rcx, %rbx, %r8, %r9, %r10, %r11, %r17, %ymm1-%ymm5
# Uses: %r13 (n), %r16 (stride), %ymm0 (0.2)

.Ljacobi_update:
    # inner_rows = n - 2
    movq    %r13, %r11
    subq    $2, %r11
    cmpq    $0, %r11
    jle     .Lrow_loop_done

    # For each interior row i from 1 to n-2
    movq    $1, %r17          # r17 = row index i
.Lrow_loop:
    # Calculate offset = i * stride
    movq    %r17, %rax
    imulq   %r16, %rax        # rax = i * stride

    # src_row = src + offset
    # dst_row = dst + offset
    leaq    (%rsi, %rax), %rbx   # rbx = src_row_start (A[i][0])
    leaq    (%rdi, %rax), %r8    # r8 = dst_row_start (B[i][0])

    # r9 = src_row - stride (points to A[i-1][0])
    movq    %rbx, %r9
    subq    %r16, %r9

    # r10 = src_row + stride (points to A[i+1][0])
    movq    %rbx, %r10
    addq    %r16, %r10

    # Move pointers to start of interior columns (index 1)
    addq    $8, %rbx    # &A[i][1]
    addq    $8, %r8     # &B[i][1]
    addq    $8, %r9     # &A[i-1][1]
    addq    $8, %r10    # &A[i+1][1]

    # num_interior_cols = n - 2
    movq    %r13, %rcx
    subq    $2, %rcx    # rcx = n - 2

    # Calculate vector count and remainder
    movq    %rcx, %rax
    shrq    $3, %rax    # rax = number of full AVX2 vectors (8 doubles)
    andq    $7, %rcx    # rcx = remaining scalar elements (0-7)

    # Vector loop
    cmpq    $0, %rax
    je      .Lvec_skip

.Lvec_loop:
    # Load 5 vectors
    # Unaligned loads for safety
    vmovupd (%rbx), %ymm1              # center: A[i][j..j+7]
    vmovupd -8(%rbx), %ymm2            # left: A[i][j-1..j+6]
    vmovupd 8(%rbx), %ymm3             # right: A[i][j+1..j+8]
    vmovupd (%r9), %ymm4               # up: A[i-1][j..j+7]
    vmovupd (%r10), %ymm5              # down: A[i+1][j..j+7]

    # sum = center + left + right + up + down
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    # result = sum * 0.2
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store to dst
    vmovupd %ymm1, (%r8)

    # Advance pointers by 64 bytes (8 doubles)
    addq    $64, %rbx
    addq    $64, %r8
    addq    $64, %r9
    addq    $64, %r10

    decq    %rax
    jne     .Lvec_loop

.Lvec_skip:
    # Scalar tail loop
    # rcx = number of remaining elements
    # Pointers are at the correct position after vector loop

.Lscalar_loop:
    cmpq    $0, %rcx
    je      .Lscalar_done

    # Load values
    movsd   (%rbx), %xmm1
    movsd   -8(%rbx), %xmm2
    movsd   8(%rbx), %xmm3
    movsd   (%r9), %xmm4
    movsd   (%r10), %xmm5

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1

    # Multiply by 0.2
    # xmm0 contains 0.2 in the low 64 bits
    mulsd   %xmm0, %xmm1

    # Store
    movsd   %xmm1, (%r8)

    addq    $8, %rbx
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10

    decq    %rcx
    jne     .Lscalar_loop

.Lscalar_done:
    # Next row
    decq    %r11
    jne     .Lrow_loop

.Lrow_loop_done:
    ret

.size jacobi2d, .-jacobi2d
