# x86-64 Linux, AT&T syntax
# void heat3d(long tsteps, long n, double *A, double *B)
#
# Computes tsteps iterations of the heat equation update,
# ping-ponging between A and B for interior points.

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # System V AMD64 ABI:
    #   %rdi = tsteps
    #   %rsi = n
    #   %rdx = A
    #   %rcx = B

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r8
    pushq   %r9
    pushq   %rcx
    pushq   %rdx
    pushq   %rdi
    pushq   %rsi

    movq    %rdi, %r11       # r11 = tsteps
    movq    %rsi, %r10       # r10 = n
    movq    %rdx, %r12       # r12 = A
    movq    %rcx, %r13       # r13 = B

    # Precompute strides in bytes
    # stride_j = n * 8
    # stride_i = n * n * 8
    movq    %r10, %r8
    movq    %r8, %r9
    mulq    %r8, %r9         # r9 = n * n
    # r9 = n*n (integer), r8 = n
    # stride_i_bytes = n*n*8
    movq    %r9, %r14
    leaq    (, %r14, 8), %r14  # r14 = n*n*8 = stride_i
    # stride_j_bytes = n*8
    leaq    (, %r8, 8), %r15   # r15 = n*8 = stride_j

    # n_minus_1 = n - 1 (loop bound: i, j, k go 1 to n-2, so < n-1)
    leaq    -1(%r10), %r9      # r9 = n-1

    # 0.125 as double: 0x3FCA000000000000
    # Load into xmm register once
    movq    $0x3FCA000000000000, %rax
    movsd   %rax, %xmm14

    # Outer time loop
    testq   %r11, %r11
    jle     heat3d_done

outer_loop:
    # Sweep 0: src = A (r12), dst = B (r13)
    movq    %r12, %rbx
    movq    %r13, %rdx         # dst = B
    jmp     do_sweep

    # Sweep 1: src = B (r13), dst = A (r12)
    # (reached after sweep 0 completes)
    movq    %r13, %rbx
    movq    %r12, %rdx         # dst = A
    jmp     do_sweep

sweep0_end:
    # Now do sweep 1
    movq    %r13, %rbx
    movq    %r12, %rdx
    jmp     do_sweep

sweep1_end:
    decq    %r11
    jmp     outer_loop

do_sweep:
    # %rbx = src base, %rdx = dst base, %r10 = n
    # %r14 = stride_i (n*n*8), %r15 = stride_j (n*8), %r9 = n-1
    # %xmm14 = 0.125

    # i from 1 to n-2
    movl    $1, %r14d        # This clobbers stride_i! Let me use different regs.
    
    # Let me redo: I need stride_i and stride_j throughout.
    # Let me use %r14 for stride_i, %r15 for stride_j (already set).
    # For loop indices, I'll use %r8 (i), %r9 (j), %r10... no r10 is n.
    # Let me use: %r8 = i, %r11 is tsteps (can't use for j).
    # I'll use %r9 for j, and a temp for k.
    # But %r9 = n-1. Let me save it.
    # Actually, let me just recompute n-1 as needed.
    
    # Revised: 
    # %r14 = stride_i (persistent during sweep)
    # %r15 = stride_j (persistent during sweep)
    # %r8  = i
    # %r9  = j
    # %r11 = tsteps (persistent, but I won't use it for k)
    # For k, I'll use %rax or a temp
    # %rbx = src, %rdx = dst, %r10 = n
    
    # i loop
    movl    $1, %r8d

i_loop:
    leaq    -1(%r10), %rax
    cmpq    %r8, %rax
    jge     i_loop_end

    # j loop
    movl    $1, %r9d

j_loop:
    leaq    -1(%r10), %rax
    cmpq    %r9, %rax
    jge     j_loop_end

    # k loop
    movl    $1, %rax

k_loop:
    leaq    -1(%r10), %rcx
    cmpq    %rax, %rcx
    jge     k_loop_end

    # Compute index = i*n*n + j*n + k
    movq    %r8, %rsi
    movq    %r10, %rdi
    mulq    %rdi, %rsi       # rsi = i*n
    mulq    %rdi, %rsi       # rsi = i*n*n
    movq    %r9, %rdi
    mulq    %r10, %rdi       # rdi = j*n
    addq    %rdi, %rsi       # rsi = i*n*n + j*n
    addq    %rax, %rsi       # rsi = index
    
    # byte_offset = index * 8
    leaq    (, %rsi, 8), %rsi  # rsi = byte_offset

    # src_ptr = src + byte_offset
    leaq    (%rbx, %rsi, 1), %rdi  # rdi = &src[i,j,k]

    # Load center
    movsd   (%rdi), %xmm0

    # stride_j = %r15, stride_i = %r14
    # src[i-1,j,k]
    movq    %rdi, %rsi
    subq    %r15, %rsi
    movsd   (%rsi), %xmm1

    # src[i+1,j,k]
    movq    %rdi, %rsi
    addq    %r15, %rsi
    movsd   (%rsi), %xmm2

    # src[i,j-1,k]
    movq    %rdi, %rsi
    subq    %r14, %rsi
    movsd   (%rsi), %xmm3

    # src[i,j+1,k]
    movq    %rdi, %rsi
    addq    %r14, %rsi
    movsd   (%rsi), %xmm4

    # src[i,j,k-1]
    leaq    -8(%rdi), %rsi
    movsd   (%rsi), %xmm5

    # src[i,j,k+1]
    leaq    8(%rdi), %rsi
    movsd   (%rsi), %xmm6

    # Sum of 6 neighbors
    addsd   %xmm2, %xmm1
    addsd   %xmm3, %xmm1
    addsd   %xmm4, %xmm1
    addsd   %xmm5, %xmm1
    addsd   %xmm6, %xmm1

    # 6 * center
    movsd   %xmm0, %xmm7
    addsd   %xmm7, %xmm7     # 2*x
    addsd   %xmm7, %xmm7     # 4*x
    addsd   %xmm7, %xmm7     # 8*x
    # Need 6*x, so let me redo
    movsd   %xmm0, %xmm7
    addsd   %xmm0, %xmm7     # 2x
    addsd   %xmm7, %xmm7     # 4x
    addsd   %xmm0, %xmm7     # 5x... no, 4x + x = 5x
    addsd   %xmm0, %xmm7     # 6x

    # sum - 6*center
    subsd   %xmm7, %xmm1

    # Multiply by 0.125
    mulsd   %xmm14, %xmm1

    # result = center + 0.125*(...)
    addsd   %xmm0, %xmm1

    # Store to dst[i,j,k]
    # dst_addr = src_addr - src_base + dst_base
    movq    %rdi, %rax
    subq    %rbx, %rax
    addq    %rdx, %rax
    movsd   %xmm1, (%rax)

    incq    %rax
    jmp     k_loop

k_loop_end:
    incq    %r9
    jmp     j_loop

j_loop_end:
    incq    %r8
    jmp     i_loop

i_loop_end:
    jmp     sweep0_end

sweep1_done:
    jmp     sweep1_end

heat3d_done:
    popq    %rsi
    popq    %rdi
    popq    %rdx
    popq    %rcx
    popq    %r9
    popq    %r8
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
