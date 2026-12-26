    .text
    .globl bicg
    .type bicg, @function

bicg:
    # System V AMD64:
    #   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r

    movq    8(%rsp), %r10         # r10 = r
    movq    %rdi, %r11            # r11 = m
    movq    %rsi, %r12            # r12 = n (remaining rows)

    # Save input pointers in callee-saved registers for later use
    movq    %rdx, %rbp            # rbp = A
    movq    %r9, %r13             # r13 = p
    movq    %rcx, %r14            # r14 = s
    # r8 = q stays in r8

    # ============================================================
    # Clear s[0..m-1] = 0.0
    # ============================================================
    vpxor   %ymm0, %ymm0, %ymm0   # zero register

    # Vector clear
    movq    %r11, %rax
    andq    $-4, %rax             # rax = m & ~3
    leaq    (%r14, %rax, 8), %r15 # r15 = end of vector portion of s
    movq    %r14, %rdx            # rdx = current s pointer

    testq   %rax, %rax
    jle     .Lclear_scalar_only

.Lclear_vec:
    vmovapd %ymm0, (%rdx)
    addq    $32, %rdx
    cmpq    %r15, %rdx
    jb      .Lclear_vec

.Lclear_scalar_only:
    # Scalar clear for tail
    leaq    (%r14, %r11, 8), %r15 # r15 = s + m*8
    testq   %rax, %rax
    jle     .Lclear_scalar_tail   # if m < 4, rdx still at r14

    # If m >= 4, rdx is at s + (m&~3)*8
    cmpq    %r15, %rdx
    je      .Lclear_done

.Lclear_scalar_loop:
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx
    cmpq    %r15, %rdx
    jb      .Lclear_scalar_loop
    jmp     .Lclear_done

.Lclear_scalar_tail:
    # m < 4, so rdx = r14 = s, need to clear m elements
    leaq    (%r14, %r11, 8), %r15
.Lclear_scalar_tail_loop:
    cmpq    %r15, %rdx
    jae     .Lclear_done
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx
    jmp     .Lclear_scalar_tail_loop

.Lclear_done:

    # ============================================================
    # Main loop over n rows
    # ============================================================
    testq   %r12, %r12
    jle     .Lend

    # Precompute: vec_count = m & ~3
    movq    %r11, %rax
    andq    $-4, %rax             # rax = vec_count (number of double elements in vector part)

.Lrow_loop:
    # For row i:
    #   dot = dot(A_row, p)
    #   s += A_row * r[i]

    vpxor   %ymm2, %ymm2, %ymm2   # ymm2 = 0.0 (dot product accumulator)

    # Load and broadcast r[i]
    vmovsd  (%r10), %xmm3
    vbroadcastsd %xmm3, %ymm3     # ymm3 = r[i] broadcast

    # Set up pointers
    movq    %rbp, %rdx            # rdx = A row pointer
    movq    %r13, %r9             # r9 = p pointer
    movq    %r14, %rcx            # rcx = s pointer

    # Vector part
    testq   %rax, %rax
    jle     .Lscalar_part

    leaq    (%rdx, %rax, 8), %r15 # r15 = end of vector part for A row

.Lvec_loop:
    # Load A[j..j+3]
    vmovapd (%rdx), %ymm4

    # ymm2 += A * p
    vmulpd  (%r9), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    # s += A * r[i]
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  (%rcx), %ymm5, %ymm5
    vmovapd %ymm5, (%rcx)

    addq    $32, %rdx
    addq    $32, %r9
    addq    $32, %rcx
    cmpq    %r15, %rdx
    jb      .Lvec_loop

.Lscalar_part:
    # Scalar tail for remaining (m & 3) elements
    # rdx, r9, rcx point to the tail
    # Compute end of current row
    movq    %r11, %r16
    andq    $3, %r16              # r16 = m & 3
    leaq    (%rdx, %r16, 8), %r15 # r15 = end of current row

    # Reduce ymm2 to scalar in xmm2
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    # Now xmm2 has the total dot product in both lanes

    # Load r[i] as scalar
    vmovsd  (%r10), %xmm1

    # Scalar tail loop
    testq   %r16, %r16
    jle     .Lstore_q

.Lscalar_loop:
    # rdx = A pointer, r9 = p pointer, rcx = s pointer
    vmovsd  (%rdx), %xmm4         # xmm4 = A[j]
    vmulsd  %xmm1, %xmm4, %xmm3   # xmm3 = A[j] * r[i]
    vaddsd  %xmm3, (%rcx), %xmm3  # s[j] += A[j] * r[i]
    vmovsd  %xmm3, (%rcx)

    vmulsd  (%r9), %xmm4, %xmm4   # xmm4 = A[j] * p[j]
    vaddsd  %xmm4, %xmm2, %xmm2   # dot product accumulator

    addq    $8, %rdx
    addq    $8, %r9
    addq    $8, %rcx
    leaq    -1(%r16), %r16
    testq   %r16, %r16
    jne     .Lscalar_loop

.Lstore_q:
    # Store q[i] = dot product (in xmm2)
    vmovsd  %xmm2, (%r8)

    # Advance to next row
    addq    $8, %r10              # r -> r + 1
    addq    $8, %r8               # q -> q + 1
    leaq    (%rbp, %r11, 8), %rax # rax = m * 8 (row stride in bytes)
    addq    %rax, %rbp            # A -> next row

    decq    %r12
    jne     .Lrow_loop

.Lend:
    vzeroupper
    ret

    .size bicg, .-bicg
