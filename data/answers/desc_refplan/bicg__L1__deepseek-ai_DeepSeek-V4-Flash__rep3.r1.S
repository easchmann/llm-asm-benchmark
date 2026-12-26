    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Load r (7th argument) from stack
    movq    8(%rsp), %r10

    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, r10 = r

    # Clear s array (m elements)
    xorl    %eax, %eax
    vxorps  %ymm0, %ymm0, %ymm0

    # Vector clear part: m/4 * 32 bytes
    movq    %rdi, %r11
    shrq    $2, %r11
    shlq    $5, %r11            # bytes for vector part
    cmpq    $4, %rdi
    jb      .Lclear_scalar
.Lclear_vector:
    vmovups %ymm0, (%rcx,%rax)
    addq    $32, %rax
    cmpq    %rax, %r11
    ja      .Lclear_vector
.Lclear_scalar:
    # scalar tail
.Lclear_scalar_loop:
    cmpq    %rax, %rdi
    je      .Lclear_done
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lclear_scalar_loop
.Lclear_done:

    # Initialize row processing
    xorl    %eax, %eax          # byte offset within a row (in elements)
    movq    %rdx, %r11          # current row pointer
    movq    %r8, %r12           # q pointer (need a temp; but we can just use r8 directly)

    # Actually, we can avoid r12 by just using r8 and advancing it.
    # We also need to count rows. Use rsi as remaining rows.

.Lrow_loop:
    testq   %rsi, %rsi
    jz      .Ldone

    # Broadcast r[i] into ymm3
    vbroadcastsd (%r10), %ymm3

    # Clear dot product accumulator
    vxorps  %ymm2, %ymm2, %ymm2

    # Vector part
    xorl    %eax, %eax          # element offset j
    movq    %rdi, %r13
    shrq    $2, %r13            # number of 4-element vectors
    cmpq    $0, %r13
    je      .Lscalar_part_vec_done

.Lvector_loop:
    # Load A[i][j..j+3]
    vmovups (%r11,%rax,8), %ymm4
    # Load p[j..j+3]
    vmovups (%r9,%rax,8), %ymm5
    # Accumulate dot product
    vmulpd  %ymm5, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    # Update s[j..j+3] += A[i][j..j+3] * r[i]
    vmulpd  %ymm3, %ymm4, %ymm6
    vmovups (%rcx,%rax,8), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovups %ymm7, (%rcx,%rax,8)
    addq    $4, %rax
    decl    %r13
    jnz     .Lvector_loop

.Lscalar_part_vec_done:
    # Reduce ymm2 to scalar
    vhaddpd %ymm2, %ymm2, %ymm2
    vperm2f128 $0x01, %ymm2, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2

    # Scalar tail: for j = rax .. m-1
.Lscalar_tail:
    cmpq    %rax, %rdi
    je      .Lstore_q
    # Load A[i][j]
    vmovsd  (%r11,%rax,8), %xmm4
    # Dot product
    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2
    # Update s[j]
    vmulsd  %xmm3, %xmm4, %xmm6
    vmovsd  (%rcx,%rax,8), %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lscalar_tail

.Lstore_q:
    vmovsd  %xmm2, (%r8)        # q[i] = sum
    addq    $8, %r8

    # Advance row pointer by 8*m bytes
    movq    %rdi, %rax
    shlq    $3, %rax
    addq    %rax, %r11

    # Advance r pointer
    addq    $8, %r10

    # decrement row count
    decq    %rsi
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size bicg, .-bicg
