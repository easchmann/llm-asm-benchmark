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
    # Actually, all these are caller-saved, so I need to be careful
    # Let me use rbp for A, and other approaches

    # Let me save: A -> rbp, p -> r13, s -> r14, and keep r10=r, r11=m, r12=n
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
    # End pointer
    leaq    (%rbp, %r11, 8), %r15 # This is wrong - rbp is A base, not current row
    # I need the end of current row. Current row starts at rbp + i*m*8
    # But I don't track i directly. Let me compute: row_start + m*8
    # Actually, rdx currently = row_start + (m&~3)*8
    # I need: row_start + m*8
    # row_start = rdx - (m&~3)*8
    # end = row_start + m*8 = rdx + ((m & 3) * 8)
    movq    %r11, %rax
    andq    $3, %rax              # rax = m & 3
    leaq    (%rdx, %rax, 8), %r15 # r15 = end of current row

    # Reduce ymm2 to scalar
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    # Now xmm2 has the partial sum (low 128 bits of ymm2 + high 128 bits)
    # Need to reduce further: add the two double-precision values in xmm2
    movq    %rax, %r15            # Save tail count
    # Reduce xmm2: we need sum of two doubles in xmm2
    # Use hadd or manual
    movq    %xmm2, %rax           # Save for later? No, let me use a different approach
    # Actually, let me just handle the scalar loop and then reduce

    # Load r[i] as scalar
    vmovsd  (%r10), %xmm1

    # We'll accumulate in xmm2, but first let's keep the current ymm2 reduced value
    # Let me use a separate accumulator. Let me restructure.

    # Better approach: keep ymm2, do scalar adds, then reduce at end.
    # But for scalar, I'll use xmm1 for r[i] and build up in a new way.

    # Let me use: ymm2 has vector dot product. For scalar tail, I'll add to it.
    # But mixing is complex. Let me just do:
    # - In scalar loop: accumulate dot product in a scalar (say, we'll use %xmm2 after reduction)

    # Let me reduce ymm2 now to get a scalar in, say, xmm2 (only use low double for now, we'll fix)
    # Actually, let me do: reduce ymm2 to a single double in xmm2
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    # Now xmm2 has two doubles: [sum_low, sum_high]
    # We need to add these two. Let me use:
    # mov the upper double and add
    # Or use vpermilpd
    vpermilpd $1, %xmm2, %xmm0    # Swap lanes: xmm0 = [sum_high, sum_low]
    vaddpd  %xmm0, %xmm2, %xmm2
    # Now xmm2 has [sum_low+sum_high, sum_high+sum_low] - both lanes have the total
    # So the dot product so far is in either lane of xmm2

    # Now do scalar tail
    movq    %rax, %r15            # r15 = tail count (m & 3)
    testq   %rax, %rax
    jle     .Lstore_q

.Lscalar_loop:
    # rdx = A pointer, r9 = p pointer, rcx = s pointer
    vmulsd  (%rdx), %xmm1, %xmm3  # xmm3 = A[j] * r[i]
    vaddsd  %xmm3, (%rcx), %xmm3  # s[j] += A[j] * r[i]
    vmovsd  %xmm3, (%rcx)

    vmulsd  (%rdx), (%r9), %xmm4  # xmm4 = A[j] * p[j]
    vaddsd  %xmm4, %xmm2, %xmm2   # dot product accumulator

    addq    $8, %rdx
    addq    $8, %r9
    addq    $8, %rcx
    leaq    -1(%r15), %r15
    testq   %r15, %r15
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
