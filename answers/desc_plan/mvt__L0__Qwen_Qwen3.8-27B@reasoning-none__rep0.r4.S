.globl mvt
.text
.p2align 4

mvt:
    # Arguments (System V ABI):
    # %edi = n
    # %rsi = x1
    # %rdx = x2
    # %rcx = y_1
    # %r8  = y_2
    # %r9  = A

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %edi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x1
    movq    %rdx, %r14      # r14 = x2
    movq    %rcx, %r15      # r15 = y_1
    # r8 = y_2, r9 = A (keep in registers)

    # ============================================================
    # First loop: x1[i] += sum_j A[i*n+j] * y_1[j]
    # ============================================================
    xorl    %eax, %eax      # i = 0
    cmpq    $0, %r12
    jle     .Lfirst_loop_done

.Lfirst_outer:
    # Compute &x1[i]
    leaq    (%r13,%rax,8), %rdx

    # Load x1[i] into xmm0
    movsd   (%rdx), %xmm0

    # Initialize vector accumulator ymm1 to 0
    vpxor   %ymm1, %ymm1, %ymm1

    # Compute base address for A row i: A + i*n*8
    movq    %r12, %r10
    imulq   %rax, %r10          # r10 = i * n
    leaq    (%r9,%r10,8), %r10  # r10 = &A[i*n] (pointer to start of row i)

    # r11 = y_1 base
    movq    %r15, %r11

    # Inner vector loop: process 4 at a time
    movq    %r12, %rcx
    shrq    $2, %rcx              # rcx = n >> 2 (number of full 4-element chunks)

.Lfirst_inner_vec:
    vmovupd (%r10), %ymm2
    vmovupd (%r11), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $32, %r10
    addq    $32, %r11
    decq    %rcx
    jnz     .Lfirst_inner_vec

    # Now handle remainder: n % 4 elements
    movq    %r12, %rcx
    andq    $3, %rcx              # rcx = remainder count (0-3)
    jz      .Lfirst_remainder_done

    # Accumulate remainder in xmm4
    xorpd   %xmm4, %xmm4

.Lfirst_rem_loop:
    movsd   (%r10), %xmm2
    movsd   (%r11), %xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm4
    addq    $8, %r10
    addq    $8, %r11
    decq    %rcx
    jnz     .Lfirst_rem_loop

.Lfirst_remainder_done:
    # Horizontal sum ymm1: lanes 0+1+2+3
    # ymm1 = [s0, s1, s2, s3]
    vpermilpd $5, %ymm1, %ymm2   # ymm2 = [s1, s0, s3, s2]
    vaddpd  %ymm1, %ymm2, %ymm1  # ymm1 = [s0+s1, s0+s1, s2+s3, s2+s3]

    # Extract and sum the two pairs
    vextractf128 $0, %ymm1, %xmm2  # xmm2 = [s0+s1, s0+s1]
    vextractf128 $1, %ymm1, %xmm3  # xmm3 = [s2+s3, s2+s3]
    vaddpd  %xmm3, %xmm2, %xmm2   # xmm2 = [s0+s1+s2+s3, s0+s1+s2+s3]

    # Add remainder (xmm4) and x1[i] (xmm0)
    addsd   %xmm4, %xmm2       # xmm2 = total_sum
    addsd   %xmm2, %xmm0       # xmm0 = x1[i] + total_sum

    # Store back to x1[i]
    movsd   %xmm0, (%rdx)

    # Next outer iteration
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lfirst_outer

.Lfirst_loop_done:
    # ============================================================
    # Second loop: x2[i] += sum_j A[j*n+i] * y_2[j]
    # ============================================================
    xorl    %eax, %eax      # i = 0
    cmpq    $0, %r12
    jle     .Lsecond_loop_done

.Lsecond_outer:
    # Load x2[i]
    leaq    (%r14,%rax,8), %rdx   # &x2[i]
    movsd   (%rdx), %xmm0

    # Precompute i*8 to avoid repeated lea in inner loop
    leaq    (%rax,%rax,4), %r10   # r10 = i * 5, then we'll fix
    # Actually simpler: just use rax in the lea directly

    # Inner loop over j
    xorl    %ecx, %ecx      # j = 0

.Lsecond_inner:
    # addr_A = A + j*n*8 + i*8
    movq    %r12, %r10
    imulq   %rcx, %r10          # r10 = j * n
    leaq    (%r9,%r10,8), %r11  # r11 = &A[j*n]
    leaq    (%r11,%rax,8), %r11 # r11 = &A[j*n + i]

    movsd   (%r11), %xmm2       # A[j*n+i]
    leaq    (%r8,%rcx,8), %r10  # &y_2[j]
    movsd   (%r10), %xmm3       # y_2[j]
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0

    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Lsecond_inner

    # Store x2[i]
    movsd   %xmm0, (%rdx)

    # Next outer iteration
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lsecond_outer

.Lsecond_loop_done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
