.file "jacobi2d.S"
.text
.p2align 4
.globl jacobi2d
.type jacobi2d, @function

# Align constant pool
.p2align 4
.Lconst_02:
    .double 0.2

jacobi2d:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r16
    pushq   %r17
    # Stack alignment: before function call rsp is 16-byte aligned.
    # After 7 pushes, rsp is 8-byte misaligned (rsp % 16 == 8).
    # We need 16-byte alignment. Pushing rsp once more aligns it.
    pushq   %rsp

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
    vmovsd  .Lconst_02(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = [0.2, 0.2, ..., 0.2]

.Louter_loop:
    # Phase 1: A -> B (src = A, dst = B)
    # We inline the update logic to avoid complex register shuffling or function call overhead with ABI clobbering issues.
    # However, we have a helper label below. Let's use the helper approach but ensure registers are preserved correctly.
    # Actually, the helper uses %rbx, %r8-r10, %rax, %rcx, %ymm1-ymm5. 
    # %rbx is callee-saved and we saved it. %r8-r10 are caller-saved. %rax, %rcx are caller-saved.
    # %ymm0 is preserved.
    # The helper will clobber %rax, %rcx, %rbx, %r8, %r9, %r10, %ymm1-%ymm5.
    # We need to be careful with %r12, %r13, %r14, %r15, %r16, %r17 which are callee-saved and we are using them.
    
    # Update B from A: dst=B (r15), src=A (r14)
    # The helper expects dst in %rdi and src in %rsi.
    movq    %r15, %rdi        # dst = B
    movq    %r14, %rsi        # src = A
    call    .Ljacobi_update

    # Update A from B: dst=A (r14), src=B (r15)
    movq    %r14, %rdi        # dst = A
    movq    %r15, %rsi        # src = B
    call    .Ljacobi_update

    decq    %r12
    jne     .Louter_loop

.Ldone:
    popq    %rsp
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
    # Use %rax for offset calculation
    # i is in %r17
    leaq    -8(%r17), %rax   # This is wrong. We want i * stride.
    # Let's recalculate: offset_bytes = i * (n*8)
    # We have stride in %r16.
    movq    %r17, %rax
    imulq   %r16, %rax       # rax = i * stride

    # src_row = src + offset
    # dst_row = dst + offset
    leaq    (%rsi, %rax), %rbx   # rbx = src_row_start (points to A[i][0])
    leaq    (%rdi, %rax), %r8    # r8 = dst_row_start (points to B[i][0])
    
    # r9 = src_row - stride (points to A[i-1][0])
    movq    %rbx, %r9
    subq    %r16, %r9
    
    # r10 = src_row + stride (points to A[i+1][0])
    movq    %rbx, %r10
    addq    %r16, %r10

    # We need to process interior columns j from 1 to n-2.
    # So we start at index 1, which is offset 8 bytes from row start.
    addq    $8, %rbx    # rbx = &A[i][1]
    addq    $8, %r8     # r8 = &B[i][1]
    addq    $8, %r9     # r9 = &A[i-1][1]
    addq    $8, %r10    # r10 = &A[i+1][1]

    # num_interior_cols = n - 2
    # We saved n-2 in %r12 at the start of the helper, but we are using %r12 as the row loop counter now.
    # Let's recompute inner cols or store it.
    movq    %r13, %rax
    subq    $2, %rax    # rax = n - 2 = num interior cols

    # Save num interior cols in %rcx for vector loop count calculation
    movq    %rax, %rcx
    shrq    $3, %rcx    # rcx = number of full AVX2 vectors (8 doubles each)
    andq    $7, %rax    # rax = remaining scalar elements (0-7)

    # Vector loop
    cmpq    $0, %rcx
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
    # xmm0 contains 0.2 in the low 64 bits
    mulsd   %xmm0, %xmm1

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
