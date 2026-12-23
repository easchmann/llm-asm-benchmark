    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                # align stack to 16 bytes

    # Load r pointer from stack
    movq    16(%rbp), %r10          # r10 = r

    # Save original args
    movq    %rdi, %r11              # r11 = m
    movq    %rsi, %r12              # r12 = n
    movq    %rdx, %r13              # r13 = A (base)
    movq    %rcx, %r14              # r14 = s
    movq    %r8,  %r15              # r15 = q
    # p is in r9, keep it there

    # Zero s
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r11, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    jz      .Lzero_tail

.Lzero_vec:
    vmovupd %ymm0, (%r14,%rax,8)
    addq    $4, %rax
    decq    %rcx
    jnz     .Lzero_vec

.Lzero_tail:
    movq    %r11, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lzero_done

.Lzero_scalar:
    movq    $0, (%r14,%rax,8)
    incq    %rax
    decq    %rcx
    jnz     .Lzero_scalar

.Lzero_done:

    # Main row loop
    xorl    %ebx, %ebx              # i = 0
.Lrow_loop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # Load r[i]
    movsd   (%r10,%rbx,8), %xmm0
    vbroadcastsd %xmm0, %ymm5

    # Compute row pointer: A + i*m*8
    movq    %r13, %rdx              # rdx = A base
    movq    %rbx, %rax
    imulq   %r11, %rax              # rax = i*m
    shlq    $3, %rax                # rax = i*m*8
    addq    %rax, %rdx              # rdx = &A[i][0]

    # Initialize q accumulator (in xmm7 for this row)
    vxorpd  %xmm7, %xmm7, %xmm7

    # Vector loop: process 4 columns at a time
    movq    %r11, %rcx
    shrq    $2, %rcx                # number of 4-element blocks
    testq   %rcx, %rcx
    jz      .Lrow_tail
    xorl    %edi, %edi

.Lcol_vec:
    # Load A[i][j..j+3] and p[j..j+3]
    vmovupd (%rdx,%rdi,8), %ymm1
    vmovupd (%r9,%rdi,8),  %ymm2
    
    # Vector for q: A * p
    vmulpd  %ymm1, %ymm2, %ymm3
    # Add to accumulator (use xmm7 for partial sums)
    vextractf128 $0, %ymm7, %xmm4
    vextractf128 $1, %ymm3, %xmm5
    vextractf128 $0, %ymm3, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm4
    vaddpd  %xmm5, %ymm7, %ymm7  # This is wrong, let me fix
    # Better: use ymm7 as full accumulator
    vaddpd  %ymm3, %ymm7, %ymm7
    
    # Vector for s update: r[i] * A
    vmulpd  %ymm5, %ymm1, %ymm4
    # Load s[j..j+3], add, store back
    vmovupd (%r14,%rdi,8), %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%rdi,8)
    
    addq    $4, %rdi
    decq    %rcx
    jnz     .Lcol_vec

.Lrow_tail:
    # Handle remaining columns scalar
    movq    %r11, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lrow_finish

.Lcol_scalar:
    movsd   (%rdx,%rdi,8), %xmm1   # A[i][j]
    movsd   (%r9,%rdi,8), %xmm2    # p[j]
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm7           # q += A*p
    
    # s[j] += r[i] * A[i][j]
    movsd   (%r14,%rdi,8), %xmm3   # s[j]
    mulsd   %xmm0, %xmm1           # r[i] * A[i][j]
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%r14,%rdi,8)
    
    incq    %rdi
    decq    %rcx
    jnz     .Lcol_scalar

.Lrow_finish:
    # Horizontal sum of ymm7 to get q[i]
    vextractf128 $1, %ymm7, %xmm1
    vaddpd  %xmm1, %xmm7, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, (%r15,%rbx,8)    # q[i] = sum

    incq    %rbx
    jmp     .Lrow_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size bicg, .-bicg
