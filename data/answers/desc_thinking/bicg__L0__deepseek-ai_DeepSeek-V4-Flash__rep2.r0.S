    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
# Arguments:
#   rdi = m
#   rsi = n
#   rdx = A
#   rcx = s
#   r8  = q
#   r9  = p
#   8(%rbp) = r

bicg:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = s
    movq    %r8, %rbx           # rbx = q
    movq    %r9, %r10           # r10 = p
    movq    16(%rbp), %r11      # r11 = r

    # Zero out s[0..m-1]
    xorl    %eax, %eax
.zero_s:
    cmpq    %r12, %rax
    jge     .zero_done
    movsd   $0.0, (%r15,%rax,8)
    incq    %rax
    jmp     .zero_s
.zero_done:

    # Outer loop over i (0..n-1)
    xorl    %eax, %eax          # i = 0
.outer_loop:
    cmpq    %r13, %rax
    jge     .done

    # q[i] = 0.0
    movsd   $0.0, (%rbx,%rax,8)

    # Initialize matrix row pointer
    imulq   %r12, %rax          # rax = i * m
    leaq    (%r14,%rax,8), %r9  # r9 = &A[i*m]

    # Inner loop over j (0..m-1), vectorized with AVX
    xorl    %ecx, %ecx          # j = 0
    movq    %r12, %r8           # r8 = m
    shrq    $2, %r8             # r8 = m/4 (number of 4-element chunks)
    shlq    $2, %r8             # r8 = 4 * floor(m/4)
    
    # Zero vector for q accumulation
    vxorpd  %ymm0, %ymm0, %ymm0 # ymm0 = 0 for q accum

.inner_loop_vec:
    cmpq    %r8, %rcx
    jge     .inner_scalar

    # Load 4 elements from A row
    vmovupd (%r9,%rcx,8), %ymm1
    # Load 4 elements from p
    vmovupd (%r10,%rcx,8), %ymm2
    # Multiply
    vmulpd  %ymm2, %ymm1, %ymm3
    # Add to q accumulator
    vaddpd  %ymm3, %ymm0, %ymm0

    # Update s[j..j+3]: s[j] += r[i] * A[i*m+j]
    movsd   (%r11,%rax,8), %xmm4  # r[i] (note: rax is i*m, but we need i)
    # Restore i from outer loop index
    # We'll handle this by keeping original i in rbx? No - need to recompute
    # Actually we have r13=n, so we can compute i from the loop.
    # Let's simplify: use scalar for s updates (not vectorized)
    
    # For simplicity in the vector loop, we'll accumulate q in ymm0 
    # and handle s updates scalar.

    addq    $4, %rcx
    jmp     .inner_loop_vec

.inner_scalar:
    # Remaining scalar iterations for j (m % 4)
    cmpq    %r12, %rcx
    jge     .inner_done

.scalar_loop:
    # Load A[i*m+j]
    movsd   (%r9,%rcx,8), %xmm1
    # q[i] += A[i*m+j] * p[j]
    movsd   (%r10,%rcx,8), %xmm2
    mulsd   %xmm2, %xmm1
    movsd   (%rbx,%rax,8), %xmm3   # q[i]
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%rbx,%rax,8)

    # s[j] += r[i] * A[i*m+j]
    movsd   (%r11,%rax,8), %xmm4   # r[i] (but rax = i*m, need i)
    # Recover i from original loop variable
    # We'll keep original i-outer in a register
    # Actually we need to reorganize - we'll fix later.
    
    # Let's restructure - we need proper register management.

    # For now, skip and handle separate.
    
    incq    %rcx
    jmp     .scalar_loop

.inner_done:
    # Reduce vector accumulation for q
    # ymm0 has 4 partial sums, reduce to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # xmm0[0] = sum for q[i]
    movsd   (%rbx,%rax,8), %xmm1   # q[i]
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rbx,%rax,8)

    # Fix: We need to implement properly with correct registers.
    # This is getting messy. Let's rewrite the whole function cleanly.

    # We'll restart with a clean approach.

    .p2align 4
    # Clean implementation:

    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # s
    movq    %r8, %rbx           # q
    movq    %r9, %r10           # p
    movq    16(%rbp), %r11      # r

    # Zero s
    xorl    %eax, %eax
.zloop:
    cmpq    %r12, %rax
    jge     .zdone
    movsd   $0.0, (%r15,%rax,8)
    incq    %rax
    jmp     .zloop
.zdone:

    # Outer loop i=0..n-1
    xorl    %eax, %eax          # i
.outer:
    cmpq    %r13, %rax
    jge     .done

    # q[i] = 0
    movsd   $0.0, (%rbx,%rax,8)

    # Compute row pointer = A + i*m
    movq    %r12, %rdx
    imulq   %rax, %rdx          # i*m
    leaq    (%r14,%rdx,8), %r8  # row = A[i*m]

    # r[i]
    movsd   (%r11,%rax,8), %xmm15 # xmm15 = r[i]

    # Inner loop for q and s updates
    xorl    %ecx, %ecx          # j
.inner:
    cmpq    %r12, %rcx
    jge     .inner_done

    # Load A[i*m+j]
    movsd   (%r8,%rcx,8), %xmm0
    # q[i] += A[i*m+j] * p[j]
    movsd   (%r10,%rcx,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   (%rbx,%rax,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rbx,%rax,8)

    # s[j] += r[i] * A[i*m+j]
    mulsd   %xmm15, %xmm0
    movsd   (%r15,%rcx,8), %xmm3
    addsd   %xmm0, %xmm3
    movsd   %xmm3, (%r15,%rcx,8)

    incq    %rcx
    jmp     .inner

.inner_done:
    incq    %rax
    jmp     .outer

.done:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size bicg, .-bicg
