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
    # Align stack to 16 bytes (it's already 8-aligned after 7 pushes; rsp mod 16 = 8, so we need one more push or adjust)
    # Actually, before push rsp is 16-byte aligned (System V). After 7 pushes, rsp is 8-byte misaligned.
    # We need 16-byte alignment for some SSE/AVX instructions if we use aligned ops, but we use unaligned (upd) so it's less critical,
    # but good practice. Let's push rsp or just accept 8-byte alignment since we use unaligned loads.
    # However, if we use vmovapd, it must be aligned. We used vmovupd, so it's fine.
    # But let's be safe and push %rsp to align to 16.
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
    # We need to load the 8-byte constant into the low 64 bits of ymm0, then broadcast?
    # Or just load the 32-byte vector. Since we only have a double constant, we can load it into xmm0 and then use vpshufd or just rely on the fact that
    # if we load a single double into ymm0, the other lanes are undefined. 
    # Better: load the double into xmm0, then use vbroadcastsd to ymm0.
    vmovsd  .Lconst_02(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm0  # ymm0 = [0.2, 0.2, ..., 0.2]

.Louter_loop:
    # Phase 1: A -> B (src = r14, dst = r15)
    movq    %r14, %rdi        # dst pointer (B)
    movq    %r15, %rsi        # src pointer (A)  -- Wait, convention: I'll use %rdi=dst, %rsi=src for the helper
    # Let's define helper signature:
    # jacobi_update(dst, src)
    # %rdi = dst, %rsi = src
    # But we also need n (r13) and stride (r16) which are in callee-saved regs.
    
    # Let's stick to a simpler approach: inline the update logic or use a helper that expects %rdi=dst, %rsi=src.
    # The helper will use r13 (n) and r16 (stride) from the saved regs.
    
    # Update B from A: dst=B (r15), src=A (r14)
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
    movq    %r17, %rax
    imulq   %r16, %rax

    # src_row = src + offset
    # dst_row = dst + offset
    # src_row_up = src_row - row_stride
    # src_row_down = src_row + row_stride
    leaq    (%rsi, %rax, 1), %rbx   # rbx = src_row
    leaq    (%rdi, %rax, 1), %r8    # r8 = dst_row
    
    # r9 = src_row - r16
    movq    %rbx, %r9
    subq    %r16, %r9
    
    # r10 = src_row + r16
    movq    %rbx, %r10
    addq    %r16, %r10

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
    # Note: using unaligned loads for safety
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
    # ymm0 has 0.2 broadcast, but we need the scalar value.
    # We can use the low 64 bits of ymm0, which is in xmm0.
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
