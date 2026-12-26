.file "jacobi2d.S"
.text
.p2align 4
.globl jacobi2d
.type jacobi2d, @function

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r16
    pushq   %r17

    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B

    movq    %rdi, %r12        # r12 = tsteps remaining
    movq    %rsi, %r13        # r13 = n
    movq    %rdx, %r14        # r14 = A ptr
    movq    %rcx, %r15        # r15 = B ptr

    # Precompute: row_stride_bytes = n * 8
    movq    %r13, %rax
    shlq    $3, %rax          # rax = n * 8
    movq    %rax, %r16        # r16 = row_stride_bytes

    # Check if tsteps <= 0
    cmpq    $0, %r12
    jle     .Ldone

    # Load constant 0.2 into ymm0
    # 0.2 in double: 0x3FC999999999999A
    # Load from constant pool
    .data
.Lconst_02:
    .double 0.2
    .text

    vmovapd .Lconst_02(%rip), %ymm0  # ymm0 = [0.2, 0.2, ..., 0.2]

.Louter_loop:
    # Phase 1: A -> B (src = r14, dst = r15)
    movq    %r14, %rsi        # src pointer
    movq    %r15, %rdi        # dst pointer
    call    .Ljacobi_update

    # Phase 2: B -> A (src = r15, dst = r14)
    movq    %r15, %rsi        # src pointer
    movq    %r14, %rdi        # dst pointer
    call    .Ljacobi_update

    decq    %r12
    jne     .Louter_loop

.Ldone:
    popq    %r17
    popq    %r16
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

# Helper: Jacobi update from src (in %rsi) to dst (in %rdi)
# r13 = n, r16 = n*8 (row stride in bytes)
# ymm0 contains 0.2 broadcast
.Ljacobi_update:
    # inner_rows = n - 2
    movq    %r13, %r12
    subq    $2, %r12
    cmpq    $0, %r12
    jle     .Lrow_loop_done

    # For each interior row i from 1 to n-2
    movq    $1, %r17
.Lrow_loop:
    # offset = i * row_stride
    movq    %r17, %rax
    imulq   %r16, %rax

    # src_row = src + offset
    # dst_row = dst + offset
    # src_row_up = src_row - row_stride
    # src_row_down = src_row + row_stride
    leaq    (%rsi, %rax, 1), %rbx   # rbx = src_row
    leaq    (%rdi, %rax, 1), %r8    # r8 = dst_row
    leaq    (%rbx, -%r16, 1), %r9   # r9 = src_row_up
    leaq    (%rbx, %r16, 1), %r10   # r10 = src_row_down

    # Start at j=1 (offset by 8 bytes)
    addq    $8, %rbx    # src_row_j1
    addq    $8, %r8     # dst_row_j1
    addq    $8, %r9     # src_row_up_j1
    addq    $8, %r10    # src_row_down_j1

    # num_interior_cols = n - 2 = r12
    movq    %r12, %rax
    movq    %rax, %rcx
    shrq    $3, %rcx    # rcx = number of full AVX2 vectors
    andq    $7, %rax    # rax = remaining scalar elements

    # Vector loop
    cmpq    $0, %rcx
    je      .Lvec_skip

.Lvec_loop:
    # Load 5 vectors
    vmovupd (%rbx), %ymm1              # center
    vmovupd -8(%rbx), %ymm2            # left
    vmovupd 8(%rbx), %ymm3             # right
    vmovupd (%r9), %ymm4               # up
    vmovupd (%r10), %ymm5              # down

    # sum = center + left + right + up + down
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    # result = sum * 0.2
    vmulpd  %ymm0, %ymm1, %ymm1

    # Store to dst
    vmovupd %ymm1, (%r8)

    # Advance pointers by 64 bytes
    addq    $64, %rbx
    addq    $64, %r8
    addq    $64, %r9
    addq    $64, %r10

    decq    %rcx
    jne     .Lvec_loop

.Lvec_skip:
    # Scalar tail loop
    # rax = number of remaining elements
    # Pointers are at the correct position after vector loop (or at j=1 if no vector loop)

.Lscalar_loop:
    cmpq    $0, %rax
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
    vmulpd  %xmm0, %xmm1, %xmm1

    # Store
    movsd   %xmm1, (%r8)

    addq    $8, %rbx
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10

    decq    %rax
    jne     .Lscalar_loop

.Lscalar_done:
    # Next row
    incq    %r17
    decq    %r12
    jne     .Lrow_loop

.Lrow_loop_done:
    ret

.size jacobi2d, .-jacobi2d
