.text
.globl lu
.type lu, @function
lu:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment:
    # r15 = n
    # r13 = A
    # r12 = ipiv
    # rbx = info (return value)
    # r14 = k (outer loop index)
    # r8  = row_k (A + k*n*8) - preserved across inner loops
    # xmm15 = abs_mask (0x7FFFFFFFFFFFFFFF) for clearing sign bit

    movq    %rdi, %r15          # n
    movq    %rsi, %r13          # A
    movq    %rdx, %r12          # ipiv
    xorq    %rbx, %rbx          # info = 0
    xorq    %r14, %r14          # k = 0

    # Load absolute value mask into xmm15
    movabsq $0x7FFFFFFFFFFFFFFF, %rax
    vmovq   %rax, %xmm15

.L_outer_loop:
    cmpq    %r14, %r15
    jle     .L_outer_done       # if k >= n, exit

    # Compute row_k = A + k * n * 8
    movq    %r14, %rax
    imulq   %r15, %rax
    leaq    (%r13,%rax,8), %r8  # r8 = &A[k*n]

    # Pivot search: find p in [k, n-1] maximizing |A[i*n+k]|
    movq    %r14, %rbp          # p = k
    vmovsd  (%r8,%r14,8), %xmm0 # A[k*n+k]
    vandpd  %xmm15, %xmm0, %xmm0 # max_val = |A[k*n+k]|
    leaq    1(%r14), %rax       # i = k+1

.L_pivot_loop:
    cmpq    %rax, %r15
    jle     .L_pivot_done       # if i >= n, done
    # Address of A[i*n+k] = A + (i*n + k)*8
    movq    %rax, %rcx
    imulq   %r15, %rcx
    addq    %r14, %rcx
    vmovsd  (%r13,%rcx,8), %xmm1
    vandpd  %xmm15, %xmm1, %xmm1 # |val|
    vucomisd %xmm0, %xmm1       # compare max_val (xmm0) with |val| (xmm1)
    jbe     .L_not_max          # if |val| <= max_val, no update
    vmovapd %xmm1, %xmm0        # max_val = |val|
    movq    %rax, %rbp          # p = i
.L_not_max:
    incq    %rax
    jmp     .L_pivot_loop

.L_pivot_done:
    # Store pivot index in ipiv[k]
    movq    %rbp, (%r12,%r14,8)

    # Check if A[p*n+k] != 0.0
    movq    %rbp, %rcx
    imulq   %r15, %rcx
    addq    %r14, %rcx
    vmovsd  (%r13,%rcx,8), %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    je      .L_pivot_zero

    # Pivot non-zero
    cmpq    %rbp, %r14
    je      .L_no_swap

    # Swap rows k and p (entire rows of length n)
    movq    %r13, %r9
    movq    %rbp, %rax
    imulq   %r15, %rax
    leaq    (%r9,%rax,8), %r9   # r9 = row_p = A + p*n*8

    # Vectorized swap (4 doubles per iteration)
    movq    %r15, %rcx
    andq    $-4, %rcx           # rcx = n & ~3 (largest multiple of 4 <= n)
    xorq    %rax, %rax          # j = 0
.L_swap_vec_loop:
    cmpq    %rcx, %rax
    jge     .L_swap_scalar
    vmovupd (%r8,%rax,8), %ymm0
    vmovupd (%r9,%rax,8), %ymm1
    vmovupd %ymm0, (%r9,%rax,8)
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .L_swap_vec_loop

.L_swap_scalar:
    cmpq    %r15, %rax
    jge     .L_no_swap
    vmovsd  (%r8,%rax,8), %xmm0
    vmovsd  (%r9,%rax,8), %xmm1
    vmovsd  %xmm0, (%r9,%rax,8)
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .L_swap_scalar

.L_no_swap:
    # Scale column k below diagonal: A[i*n+k] /= A[k*n+k]
    vmovsd  (%r8,%r14,8), %xmm0       # divisor = A[k*n+k]
    leaq    1(%r14), %rax             # i = k+1
.L_scale_loop:
    cmpq    %rax, %r15
    jle     .L_scale_done
    movq    %rax, %rcx
    imulq   %r15, %rcx
    addq    %r14, %rcx
    vmovsd  (%r13,%rcx,8), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rcx,8)
    incq    %rax
    jmp     .L_scale_loop
.L_scale_done:
    jmp     .L_after_pivot_check

.L_pivot_zero:
    testq   %rbx, %rbx
    jnz     .L_after_pivot_check
    leaq    1(%r14), %rbx             # info = k+1

.L_after_pivot_check:
    # Rank-1 update: A[i*n+j] -= A[i*n+k] * A[k*n+j] for i,j > k
    leaq    1(%r14), %rax             # i = k+1
.L_update_i_loop:
    cmpq    %rax, %r15
    jle     .L_update_done
    # row_i = A + i*n*8
    movq    %rax, %rcx
    imulq   %r15, %rcx
    leaq    (%r13,%rcx,8), %r9        # r9 = row_i
    # multiplier = A[i*n+k]
    vmovsd  (%r9,%r14,8), %xmm0
    vbroadcastsd %xmm0, %ymm0         # broadcast multiplier to ymm0
    # Pointers to start of update region (column k+1)
    leaq    8(%r8,%r14,8), %r10       # r10 = &A[k*n + k+1]
    leaq    8(%r9,%r14,8), %r11       # r11 = &A[i*n + k+1]
    # Number of columns to update: n - k - 1
    movq    %r15, %rcx
    subq    %r14, %rcx
    decq    %rcx                      # rcx = p = n - k - 1
    # Vectorized loop (4 doubles per iteration)
    movq    %rcx, %rbp
    andq    $-4, %rbp                 # rbp = vector_limit = p & ~3
    xorq    %rdx, %rdx                # j_offset = 0
.L_update_j_vec:
    cmpq    %rbp, %rdx
    jge     .L_update_j_scalar
    vmovupd (%r10,%rdx,8), %ymm1      # load 4 elements from row_k
    vmovupd (%r11,%rdx,8), %ymm2      # load 4 elements from row_i
    vmulpd  %ymm1, %ymm0, %ymm1       # multiplier * row_k segment
    vsubpd  %ymm1, %ymm2, %ymm2       # row_i segment -= product
    vmovupd %ymm2, (%r11,%rdx,8)      # store back
    addq    $4, %rdx
    jmp     .L_update_j_vec
.L_update_j_scalar:
    cmpq    %rcx, %rdx
    jge     .L_update_i_next
    vmovsd  (%r10,%rdx,8), %xmm1
    vmovsd  (%r11,%rdx,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vsubsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rdx,8)
    incq    %rdx
    jmp     .L_update_j_scalar
.L_update_i_next:
    incq    %rax
    jmp     .L_update_i_loop
.L_update_done:

    incq    %r14
    jmp     .L_outer_loop

.L_outer_done:
    movq    %rbx, %rax                # return info
    vzeroupper                        # avoid AVX-SSE transition penalty

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size lu, .-lu
