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
    movq    %rdx, %r14        # r14 = A ptr (we'll save/restore for phases)
    movq    %rcx, %r15        # r15 = B ptr

    # Precompute: n_bytes = n * 8
    movq    %r13, %rax
    shlq    $3, %rax          # rax = n * 8 = row stride in bytes
    movq    %rax, %r16        # r16 = row_stride_bytes

    # Check if tsteps <= 0
    cmpq    $0, %r12
    jle     .Ldone

    # Load constant 0.2 into a YMM register
    # 0.2 in double: 0x3FC999999999999A
    movl    $0x9999999A, %eax
    movl    $0x3FC00000, %edx
    # Build the 64-bit constant: 0x3FC999999999999A
    # Actually, let's just use a direct load from a constant pool or construct it.
    # Constructing 0.2 as double bits:
    # Sign=0, Exponent=0x3FC (1023-1 = 1022 -> 0x3FC), Mantissa = 0x999999999999A... 
    # Wait, 0.2 = 1/5. 
    # Double representation of 0.2:
    # 0.2 * 2^52 = 900719925474099.2 -> round to 900719925474099
    # 900719925474099 in hex:
    # 900719925474099 / 16 = 56294995342131 r 3
    # ... let's just use a known constant.
    # 0.2 = 0x3FC999999999999A
    movl    $0x9999999A, %eax
    movl    $0x3FC00000, %edx
    movq    %rdx, %r8         # r8 = high 32 bits
    orl     %eax, %edx        # Wait, edx already has high part. 
    # Let's do it carefully.
    # bits = 0x3FC999999999999A
    # Low 32: 0x9999999A
    # High 32: 0x00003FC9
    movl    $0x9999999A, %eax
    movl    $0x00003FC9, %edx
    # Combine into a register? We can't easily OR into a 64-bit reg from two 32-bit regs without 64-bit ops.
    # Better: load from memory. But we can't allocate memory easily in inline asm without .data section.
    # Let's use a .data section for the constant.
    .data
.Lconst_02:
    .double 0.2
.Lconst_02q:
    .quad   0x3FC999999999999A  # Actually, .double should be fine. Let's use vload.

    .text
    # Load constant 0.2 broadcasted to YMM
    vmovapd .Lconst_02(%rip), %ymm0  # ymm0 = [0.2, 0.2, ..., 0.2]
    # We need to preserve ymm0? No, we can reload each time or keep it.
    # We'll keep it in ymm0 for the entire function.

.Louter_loop:
    # Phase 1: A -> B
    # src = A (r14), dst = B (r15)
    call    .Ljacobi_row_loop

    # Phase 2: B -> A
    # src = B (r15), dst = A (r14)
    call    .Ljacobi_row_loop_swap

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

# Helper: Jacobi update from src (in %r14) to dst (in %r15)
# Assumes r13 = n, r16 = n*8
.Ljacobi_row_loop:
    # n = r13
    # inner_rows = n - 2
    movq    %r13, %r12
    subq    $2, %r12
    # If n-2 <= 0, return (but n>=3 so n-2>=1)
    cmpq    $0, %r12
    jle     .Lrow_loop_done1

    # For each row i from 1 to n-2
    # We'll use r12 as counter
    # Pointers:
    # src_row = src + i * n*8
    # dst_row = dst + i * n*8
    # src_row_up = src_row - n*8
    # src_row_down = src_row + n*8

    # Initialize i = 1
    movq    $1, %r17
.Lrow_loop1:
    # Compute pointers for row i
    # offset = i * n * 8
    movq    %r17, %rax
    imulq   %r16, %rax
    # src_row = r14 + rax
    leaq    (%r14, %rax, 1), %rbx   # rbx = src_row
    leaq    (%r15, %rax, 1), %r8    # r8 = dst_row
    # src_row_up = rbx - r16
    leaq    (%rbx, -%r16, 1), %r9   # r9 = src_row_up
    # src_row_down = rbx + r16
    leaq    (%rbx, %r16, 1), %r10   # r10 = src_row_down

    # Process interior columns j from 1 to n-2
    # num_cols = n - 2 = r12
    movq    %r12, %rax
    # Vector width = 8 doubles (AVX2)
    # Vector byte width = 64
    # num_vec = rax >> 3
    # rem = rax & 7

    # Start of row data: j=1
    # So we start at src_row + 8, src_row_up + 8, src_row_down + 8, dst_row + 8
    # Let's set pointers to j=1
    addq    $8, %rbx    # src_row_j1
    addq    $8, %r8     # dst_row_j1
    addq    $8, %r9     # src_row_up_j1
    addq    $8, %r10    # src_row_down_j1

    movq    %rax, %rcx
    shrq    $3, %rcx    # rcx = number of full AVX2 vectors
    movq    %rax, %rax
    andq    $7, %rax    # rax = remaining scalar elements

    # Vector loop
    jne     .Lvec_skip  # Wait, jne checks rcx? No, rcx is in cl? No, cmp is not set.
    # Let's do:
    cmpq    $0, %rcx
    je      .Lvec_skip

.Lvec_loop:
    # Load center: [src_row_j1 + (k-1)*64]
    # We'll use rbx as base for center, r9 for up, r10 for down, r8 for dst
    # Left: center - 8
    # Right: center + 8
    
    vmovupd (%rbx), %ymm1        # center
    vmovupd (%rbx, -8, 1), %ymm2 # left
    vmovupd (%rbx, 8, 1), %ymm3  # right
    vmovupd (%r9), %ymm4         # up
    vmovupd (%r10), %ymm5        # down

    # sum = center + left + right + up + down
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    # result = sum * 0.2
    vmulpd  %ymm0, %ymm1, %ymm1  # ymm0 holds 0.2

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
    # Pointers are already at the correct position after vector loop
    # If no vector loop, they are at j=1
    # If vector loop ran, they are at j = 1 + 8*rcx_initial
    
.Lscalar_loop1:
    cmpq    $0, %rax
    je      .Lscalar_done1
    # Load values
    movsd   (%rbx), %xmm1
    movsd   (%rbx, -8, 1), %xmm2
    movsd   (%rbx, 8, 1), %xmm3
    movsd   (%r9), %xmm4
    movsd   (%r10), %xmm5

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1

    # Multiply by 0.2 (xmm0)
    # ymm0 contains 0.2 in all 8 slots, xmm0 is the low 128 bits
    vmulpd  %xmm0, %xmm1, %xmm1

    movsd   %xmm1, (%r8)

    addq    $8, %rbx
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10

    decq    %rax
    jne     .Lscalar_loop1

.Lscalar_done1:
    # Next row
    incq    %r17
    decq    %r12
    jne     .Lrow_loop1

.Lrow_loop_done1:
    ret

# Helper: Jacobi update from src (in %r15) to dst (in %r14)
# Note: r14 holds A, r15 holds B
# In phase 2, src=B (r15), dst=A (r14)
# So we swap the roles of r14 and r15 in the logic
# Let's write a separate routine or swap registers
.Ljacobi_row_loop_swap:
    # src = r15 (B), dst = r14 (A)
    # n = r13
    movq    %r13, %r12
    subq    $2, %r12
    cmpq    $0, %r12
    jle     .Lrow_loop_done2

    movq    $1, %r17
.Lrow_loop2:
    movq    %r17, %rax
    imulq   %r16, %rax
    # src_row = r15 + rax (B row)
    # dst_row = r14 + rax (A row)
    leaq    (%r15, %rax, 1), %rbx   # rbx = src_row (B)
    leaq    (%r14, %rax, 1), %r8    # r8 = dst_row (A)
    leaq    (%rbx, -%r16, 1), %r9   # r9 = src_row_up (B)
    leaq    (%rbx, %r16, 1), %r10   # r10 = src_row_down (B)

    addq    $8, %rbx
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10

    movq    %r12, %rax
    movq    %rax, %rcx
    shrq    $3, %rcx
    andq    $7, %rax

    cmpq    $0, %rcx
    je      .Lvec_skip2

.Lvec_loop2:
    vmovupd (%rbx), %ymm1
    vmovupd (%rbx, -8, 1), %ymm2
    vmovupd (%rbx, 8, 1), %ymm3
    vmovupd (%r9), %ymm4
    vmovupd (%r10), %ymm5

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1

    vmulpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%r8)

    addq    $64, %rbx
    addq    $64, %r8
    addq    $64, %r9
    addq    $64, %r10

    decq    %rcx
    jne     .Lvec_loop2

.Lvec_skip2:
.Lscalar_loop2:
    cmpq    $0, %rax
    je      .Lscalar_done2
    movsd   (%rbx), %xmm1
    movsd   (%rbx, -8, 1), %xmm2
    movsd   (%rbx, 8, 1), %xmm3
    movsd   (%r9), %xmm4
    movsd   (%r10), %xmm5

    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1

    vmulpd  %xmm0, %xmm1, %xmm1

    movsd   %xmm1, (%r8)

    addq    $8, %rbx
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r10

    decq    %rax
    jne     .Lscalar_loop2

.Lscalar_done2:
    incq    %r17
    decq    %r12
    jne     .Lrow_loop2

.Lrow_loop_done2:
    ret

.size jacobi2d, .-jacobi2d
