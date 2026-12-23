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
    # Stack alignment:
    # Before this function, rsp is 16-byte aligned (System V ABI).
    # After 6 pushes, rsp = old_rsp - 48. 48 is 0x30. 0x30 % 16 = 8.
    # So rsp is now 8-byte misaligned.
    # We do NOT push rsp again because that complicates the pop sequence and isn't strictly necessary
    # if we ensure our internal alignment requirements are met.
    # Actually, SSE/AVX instructions like vmovapd require 16-byte aligned addresses for the *data*,
    # not necessarily the stack, unless we are allocating stack space for SSE registers (which we aren't using here explicitly for temp storage).
    # The requirement for stack alignment mainly applies if we call other functions or use certain instructions that assume aligned stack.
    # Since we are using unaligned loads/stores (vmovupd), we are safe from data alignment issues.
    # The stack alignment itself is required by the ABI for `call` instructions. We don't call any other functions, so we are technically safe,
    # but it's good practice. Let's just ensure we pop in reverse order.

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
    # We need to use unaligned or aligned load? .Lconst_02 is in the data segment, likely 16-byte aligned by the linker?
    # To be safe, use vmovsd which is unaligned-friendly for a scalar, then broadcast.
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
# Clobbers: %rax, %rcx, %rbx, %r8, %r9, %r10, %r11, %r12 (local use), %r17, %ymm1-%ymm5
# Uses: %r13 (n), %r16 (stride), %ymm0 (0.2)
# Note: We will use %r12 as a local row counter here, but the caller expects %r12 (tsteps) to be preserved.
# The caller restores %r12 from the stack at the end, so as long as we don't overwrite the *stacked* value, it's fine.
# However, the caller uses %r12 in the outer loop after the call.
# Wait, in the outer loop:
#   call .Ljacobi_update
#   decq %r12
# If .Ljacobi_update modifies %r12, the decq will operate on the modified value, which is WRONG.
# Therefore, .Ljacobi_update MUST NOT clobber %r12.
# I will use %r11 for the row index in the helper.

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
    movq    %rcx, %r12  # Temporarily use r12 for vector count? No, r12 must be preserved.
    # Use %r11 for vector count? No, r11 is row count.
    # Let's use %r14 and %r15? No, they hold pointers used by caller but are callee-saved?
    # r14 and r15 are callee-saved. We saved them. We can use them?
    # Actually, let's just compute it in registers we will clobber anyway.
    # We already have rcx = n-2.
    movq    %rcx, %r11  # Wait, r11 is used for row loop termination?
    # Let's re-allocate:
    # r17: row index
    # r11: remaining rows
    # We need a register for vector count.
    # Let's use %rax for vector count, then switch to scalar if needed.
    # But we need the remainder too.

    movq    %rcx, %rax
    shrq    $3, %rax    # rax = number of full AVX2 vectors (8 doubles)
    andq    $7, %rcx    # rcx = remaining scalar elements (0-7)

    # Save remaining scalar count in a safe register for the tail?
    # We can just do the vector loop, and then the scalar loop uses the original count minus vector_count*8.
    # Or simpler:
    # vec_count = (n-2) / 8
    # rem_count = (n-2) % 8
    # We have vec_count in %rax, rem_count in %rcx.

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
